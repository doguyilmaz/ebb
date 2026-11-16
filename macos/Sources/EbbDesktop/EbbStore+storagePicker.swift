extension EbbStore {
    func finishStoragePickerDismissal() {
        guard let action = pendingStorageAction else { return }
        pendingStorageAction = nil
        switch action {
        case .scan(let path, let owner):
            Task { if client === owner { await scan(root: path, full: true) } }
        case .chooseFolder: Task { await browseForScan() }
        }
    }
}
