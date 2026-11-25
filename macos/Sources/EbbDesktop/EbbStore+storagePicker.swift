import AppKit
import Combine
import EbbCore

extension EbbStore {
    var savedLocationNeedsChoice: Bool {
        guard let root = status?.last?.root else { return false }
        return liveScan.savedLocationIssue?.root == root || liveScan.notice == .locationUnavailable(root)
    }

    func resetSavedLocationCheck() {
        savedLocationCheck?.cancel()
        savedLocationCheck = nil
        if liveScan.savedLocationIssue != nil { liveScan.savedLocationIssue = nil }
    }

    func checkSavedLocation(on owner: EbbClient) {
        guard engineCapabilities.contains("bound-scan-root-v1"), let saved = status?.last,
              let identity = saved.rootIdentity, !identity.isEmpty else { return }
        savedLocationCheck = Task { [weak self] in
            let issue: SavedLocationIssue
            do {
                let request = StorageSelectionRequest(path: saved.root, expectedRootIdentity: identity)
                let observed: StorageSelection = try await owner.post("/storage/selection", body: request, timeout: 12)
                guard observed.path == saved.root, !observed.identity.isEmpty,
                      observed.identity != identity else { return }
                issue = .changed(saved.root)
            } catch EbbClientError.http(409, _, let code) where code == "scan-location-changed" {
                issue = .changed(saved.root)
            } catch EbbClientError.http(409, _, let code) where code == "scan-location-unavailable" {
                issue = .unavailable(saved.root)
            } catch {
                return
            }
            // A detached disk or a replacement snapshot may have arrived while
            // the service was checking the original snapshot's metadata.
            guard !Task.isCancelled, let self, client === owner, status?.last == saved,
                  liveScan.savedLocationIssue == nil else { return }
            liveScan.savedLocationIssue = issue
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
        guard client != nil, let saved = status?.last, saved.rootIdentity != nil,
              mount.hasPrefix("/"), mount != "/", saved.root == mount || saved.root.hasPrefix(mount + "/"),
              liveScan.savedLocationIssue != .unmounted(saved.root) else { return }
        liveScan.savedLocationIssue = .unmounted(saved.root)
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
