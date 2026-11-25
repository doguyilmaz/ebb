import AppKit
import Combine

extension EbbStore {
    var savedLocationNeedsChoice: Bool {
        guard let root = status?.last?.root else { return false }
        return liveScan.detachedSavedRoot == root || liveScan.notice == .locationUnavailable(root)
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
              liveScan.detachedSavedRoot != saved.root else { return }
        liveScan.detachedSavedRoot = saved.root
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
