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
        return currentSavedLocationIssue != nil || liveScan.notice?.unavailableLocation == root
    }

    var canUseSavedLocation: Bool {
        !liveScan.checkingSavedLocation && currentSavedLocationIssue == nil
    }

    func resetSavedLocationCheck(keeping issue: SavedLocationIssue? = nil) {
        savedLocationCheck?.cancel()
        savedLocationCheck = nil
        if liveScan.checkingSavedLocation { liveScan.checkingSavedLocation = false }
        if liveScan.savedLocationIssue != issue { liveScan.savedLocationIssue = issue }
    }

    @discardableResult
    func markSavedLocationUnavailable(_ saved: Meta, failure: ScanLocationFailure? = nil) -> Bool {
        guard status?.last == saved, saved.rootIdentity?.isEmpty == false, currentSavedLocationIssue == nil else { return false }
        resetSavedLocationCheck(keeping: failure.map { .diagnosed(saved.root, $0) } ?? .unavailable(saved.root))
        return true
    }

    func checkSavedLocation(on owner: EbbClient, recovering earlierIssue: SavedLocationIssue? = nil) {
        guard client === owner, engineCapabilities.contains("bound-scan-root-v1"), let saved = status?.last,
              let identity = saved.rootIdentity, !identity.isEmpty else { return }
        savedLocationCheck?.cancel()
        let earlierNotice = liveScan.notice
        if !liveScan.checkingSavedLocation { liveScan.checkingSavedLocation = true }
        savedLocationCheck = Task { [weak self] in
            defer {
                if !Task.isCancelled {
                    self?.savedLocationCheck = nil
                    self?.liveScan.checkingSavedLocation = false
                }
            }
            let issue: SavedLocationIssue?
            do {
                let needsReadCheck = earlierIssue != nil
                let request = StorageSelectionRequest(path: saved.root, expectedRootIdentity: identity,
                    reportLocationReason: true, requireReadable: needsReadCheck ? true : nil)
                let observed: StorageSelection = try await owner.post("/storage/selection", body: request, timeout: 12)
                if observed.path != saved.root || observed.identity.isEmpty || (needsReadCheck && observed.readable != true) {
                    issue = .unverified(saved.root)
                } else {
                    issue = observed.identity == identity ? nil : .changed(saved.root)
                }
            } catch EbbClientError.http(409, _, let code) {
                issue = SavedLocationIssue(root: saved.root, checkCode: code) ?? .unverified(saved.root)
            } catch {
                issue = .unverified(saved.root)
            }
            // A detached disk or a replacement snapshot may have arrived while
            // the service was checking the original snapshot's metadata.
            guard !Task.isCancelled, let self, client === owner, status?.last == saved else { return }
            if let earlierIssue {
                guard liveScan.savedLocationIssue == earlierIssue else { return }
                if issue == nil {
                    unmountedScanVolumes = unmountedScanVolumes.filter { !contains(saved.root, inVolume: $0) }
                    exploreState.invalidateDirectory()
                    if liveScan.notice?.unavailableLocation == saved.root { liveScan.notice = nil }
                    liveScan.savedLocationIssue = nil
                } else if let issue, issue != earlierIssue {
                    if case .unverified = issue { return }
                    // If metadata remains unreachable after an eject, keep the
                    // measured disconnect. A later specific diagnosis supersedes it.
                    if case .unmounted = earlierIssue, case .unavailable = issue { return }
                    liveScan.savedLocationIssue = issue
                    if liveScan.notice?.unavailableLocation == saved.root { liveScan.notice = nil }
                }
            } else if liveScan.savedLocationIssue == nil, let issue {
                liveScan.savedLocationIssue = issue
            } else if issue == nil, liveScan.savedLocationIssue == nil,
                      earlierNotice?.unavailableLocation == saved.root, liveScan.notice == earlierNotice {
                liveScan.notice = nil
            }
        }
    }

    func recheckSavedLocation() {
        guard let client, let issue = currentSavedLocationIssue, issue.canRecheck,
              !liveScan.checkingSavedLocation else { return }
        checkSavedLocation(on: client, recovering: issue)
    }

    func revalidateSavedLocationOnActivation() {
        let issue = currentSavedLocationIssue
        guard let client, savedLocationCheck == nil, issue?.canRecheck != false else { return }
        checkSavedLocation(on: client, recovering: issue)
    }

    func observeStorageVolumes(_ center: NotificationCenter) {
        storageVolumes = StorageVolumeEvent.publisher(in: center).sink { [weak self] event in
            switch event {
            case .unmounted(let mount): self?.volumeUnmounted(at: mount)
            case .mounted(let mount):
                guard let self, let client, let saved = status?.last, contains(saved.root, inVolume: mount) else { return }
                // A completed mount can arrive without an earlier eject. The
                // newly attached filesystem must still prove the saved identity.
                checkSavedLocation(on: client, recovering: currentSavedLocationIssue)
            case .woke:
                guard let self, let client else { return }
                checkSavedLocation(on: client, recovering: currentSavedLocationIssue)
            }
        }
    }

    private func volumeUnmounted(at mount: String) {
        guard mount.hasPrefix("/"), mount != "/" else { return }
        imageChoices.volumeUnmounted(at: mount)
        pdfChoices.volumeUnmounted(at: mount)
        imageSearch.volumeUnmounted(at: mount)
        pdfSearch.volumeUnmounted(at: mount)
        if duplicateChoices.markIndependentFolderUnmounted(at: mount) { folderDuplicateSearch.cancel() }
        if let plan = reviewPlan, let folder = plan.folderLocation, DuplicateSearchScope.contains(folder, in: mount) {
            disconnectedFolderReview = plan.id
        }
        guard client != nil,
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
        guard !working, !liveScan.checkingSavedLocation, client != nil, !Task.isCancelled, let saved = status?.last else { return }
        if savedLocationNeedsChoice {
            showStoragePicker = true
            return
        }
        await scan(root: saved.root, full: full, expectedRootIdentity: saved.rootIdentity)
    }

    func rescanRemountedLocation() async {
        guard let saved = status?.last, currentSavedLocationIssue?.failure == .remounted,
              let identity = saved.rootIdentity, !liveScan.checkingSavedLocation else { return }
        await scan(root: saved.root, full: true, expectedRootIdentity: identity,
                   bindChosenLocation: true, reconnecting: saved)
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

    func requestSyncedFolderChoice(using owner: EbbClient) {
        guard showStoragePicker, client === owner, !working, supportsKeepingScanFolder else { return }
        pendingStorageAction = .chooseSyncedFolder(owner)
        showStoragePicker = false
    }

    func finishStoragePickerDismissal() {
        guard let action = pendingStorageAction else { return }
        pendingStorageAction = nil
        switch action {
        case .scan(let selection, let owner):
            Task { if client === owner { await scan(root: selection.path, full: true, expectedRootIdentity: selection.identity) } }
        case .chooseFolder: Task { await browseForScan() }
        case .chooseSyncedFolder(let owner):
            Task { if client === owner { await browseForScan(protectingFolder: true) } }
        case .rescanRemounted(let saved, let owner):
            Task { if client === owner, status?.last == saved { await rescanRemountedLocation() } }
        }
    }
}
