extension EbbStore {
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
