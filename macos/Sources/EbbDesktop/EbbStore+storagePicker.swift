import AppKit
import Combine
import EbbCore

extension EbbStore {
    var supportsKeepingScanFolder: Bool {
        engineCapabilities.contains("bound-scan-root-v1") && engineCapabilities.contains("settings-compare-v1") &&
            engineCapabilities.contains("protected-scan-settings-v1")
    }

    func keepScanFolder(_ path: String, using owner: EbbClient) async throws -> Bool {
        let rule = try ProtectionRule.folderPattern(path: path, supportsEscaping: supportsEscapedProtection)
        let baseline: EbbCore.Settings = try await owner.get("/settings")
        guard client === owner, !Task.isCancelled else { return false }
        if baseline.protect.contains(rule) { return true }

        let updated = EbbCore.Settings(root: baseline.root, threads: baseline.threads, staleDays: baseline.staleDays,
            largeFile: baseline.largeFile, protect: baseline.protect + [rule], backgroundScans: baseline.backgroundScans,
            lowSpaceGb: baseline.lowSpaceGb)
        let saved = await saveSettings(updated, matching: baseline, requireComparison: true)
        guard client === owner, !Task.isCancelled else { return false }
        guard saved, settings?.protect.contains(rule) == true else {
            if error == nil { error = "Folder protection couldn’t be confirmed. Choose the folder again to retry." }
            return false
        }
        return true
    }

    var currentSavedLocationIssue: SavedLocationIssue? {
        guard let issue = liveScan.savedLocationIssue, issue.root == status?.last?.root else { return nil }
        return issue
    }

    var savedLocationNeedsChoice: Bool {
        guard let root = status?.last?.root else { return false }
        return currentSavedLocationIssue != nil || liveScan.notice == .locationUnavailable(root)
    }

    func resetSavedLocationCheck(keeping issue: SavedLocationIssue? = nil) {
        savedLocationCheck?.cancel()
        savedLocationCheck = nil
        if liveScan.savedLocationIssue != issue { liveScan.savedLocationIssue = issue }
    }

    func checkSavedLocation(on owner: EbbClient, recheckingUnmount: Bool = false) {
        guard engineCapabilities.contains("bound-scan-root-v1"), let saved = status?.last,
              let identity = saved.rootIdentity, !identity.isEmpty else { return }
        savedLocationCheck?.cancel()
        savedLocationCheck = Task { [weak self] in
            let issue: SavedLocationIssue?
            do {
                let request = StorageSelectionRequest(path: saved.root, expectedRootIdentity: identity)
                let observed: StorageSelection = try await owner.post("/storage/selection", body: request, timeout: 12)
                guard observed.path == saved.root, !observed.identity.isEmpty else { return }
                issue = observed.identity == identity ? nil : .changed(saved.root)
            } catch EbbClientError.http(409, _, let code) where code == "scan-location-changed" {
                issue = .changed(saved.root)
            } catch EbbClientError.http(409, _, let code) where code == "scan-location-unavailable" {
                issue = .unavailable(saved.root)
            } catch {
                return
            }
            // A detached disk or a replacement snapshot may have arrived while
            // the service was checking the original snapshot's metadata.
            guard !Task.isCancelled, let self, client === owner, status?.last == saved else { return }
            if recheckingUnmount {
                guard issue == nil, liveScan.savedLocationIssue == .unmounted(saved.root) else { return }
                unmountedScanVolumes = unmountedScanVolumes.filter { !contains(saved.root, inVolume: $0) }
                liveScan.savedLocationIssue = nil
            } else if liveScan.savedLocationIssue == nil, let issue {
                liveScan.savedLocationIssue = issue
            }
        }
    }

    func observeVolumeUnmounts(_ center: NotificationCenter) {
        volumeUnmounts = center.publisher(for: NSWorkspace.didUnmountNotification)
            .receive(on: DispatchQueue.main)
            .compactMap { $0.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL }
            .filter(\.isFileURL)
            .map(\.path)
            .sink { [weak self] in self?.volumeUnmounted(at: $0) }
    }

    private func volumeUnmounted(at mount: String) {
        guard client != nil, mount.hasPrefix("/"), mount != "/",
              scanRoots(in: status).contains(where: { contains($0, inVolume: mount) }) else { return }
        unmountedScanVolumes.insert(mount)
        if let saved = status?.last, saved.rootIdentity != nil, contains(saved.root, inVolume: mount) {
            // An in-flight verification cannot overrule a newer unmount.
            resetSavedLocationCheck(keeping: .unmounted(saved.root))
        }
    }

    func savedUnmount(in status: Status) -> SavedLocationIssue? {
        guard !unmountedScanVolumes.isEmpty else { return nil }
        let roots = scanRoots(in: status)
        unmountedScanVolumes = unmountedScanVolumes.filter { mount in roots.contains { contains($0, inVolume: mount) } }
        guard let saved = status.last, saved.rootIdentity != nil,
              unmountedScanVolumes.contains(where: { contains(saved.root, inVolume: $0) }) else { return nil }
        return .unmounted(saved.root)
    }

    private func scanRoots(in status: Status?) -> [String] {
        var roots: [String] = []
        if let saved = status?.last, saved.rootIdentity != nil { roots.append(saved.root) }
        if let scan = status?.scan, scan.running, let root = scan.root { roots.append(root) }
        if case .starting(_, let root) = liveScan.command { roots.append(root) }
        if let progress = liveScan.progress { roots.append(progress.path) }
        return roots
    }

    private func contains(_ root: String, inVolume mount: String) -> Bool {
        root == mount || root.hasPrefix(mount + "/")
    }

    func scanSavedLocation(full: Bool) async {
        guard !working, client != nil, !Task.isCancelled, let saved = status?.last else { return }
        if savedLocationNeedsChoice {
            showStoragePicker = true
            return
        }
        await scan(root: saved.root, full: full, expectedRootIdentity: saved.rootIdentity)
    }

    func scanCurrentLocation() async {
        guard !working, client != nil, !Task.isCancelled else { return }
        if status?.last != nil {
            await scanSavedLocation(full: true)
            return
        }
        if liveScan.notice?.needsLocationChoice == true {
            showStoragePicker = true
            return
        }
        switch liveScan.firstScanLocation {
        case .verified(let path, let identity): await scan(root: path, full: true, expectedRootIdentity: identity)
        case .unverified: showStoragePicker = true
        case nil: await scan(full: true)
        }
    }

    func finishStoragePickerDismissal() {
        guard let action = pendingStorageAction else { return }
        pendingStorageAction = nil
        switch action {
        case .scan(let selection, let owner):
            Task { if client === owner { await scan(root: selection.path, full: true, expectedRootIdentity: selection.identity) } }
        case .chooseFolder: Task { await browseForScan() }
        }
    }
}
