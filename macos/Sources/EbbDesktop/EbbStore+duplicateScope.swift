import AppKit

extension EbbStore {
    func chooseDuplicateFolder() async {
        guard section == .duplicates, !working, !duplicateChoices.choosingFolder,
              let root = status?.last?.root, let client else { return }
        duplicateChoices.choosingFolder = true
        defer { duplicateChoices.choosingFolder = false }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.canCreateDirectories = false
        panel.allowsMultipleSelection = false; panel.treatsFilePackagesAsDirectories = false
        panel.directoryURL = URL(fileURLWithPath: duplicateChoices.scope(for: root) ?? root)
        panel.prompt = "Choose folder"
        panel.message = "Choose a folder from this scan. To search another location, scan it first."
        guard await panel.begin() == .OK, let url = panel.url, self.client === client,
              section == .duplicates, !working, status?.last?.root == root else { return }
        // This is a presentation boundary only. The engine resolves the path
        // against its current scan and is the authority for admitting work.
        guard let path = DuplicateSearchScope.pathInScan(url.path, root: root) else {
            error = "Choose a folder inside \(DiskFormat.locationName(root)), or scan the other location first."
            return
        }
        duplicateChoices.scopeRoot = root
        duplicateChoices.scopePath = path
    }
}
