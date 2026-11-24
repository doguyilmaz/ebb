extension EbbStore {
    func scanCurrentLocation() async {
        guard !working, client != nil, !Task.isCancelled else { return }
        if let saved = status?.last {
            await scan(root: saved.root, full: true)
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
