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
        if let reference = duplicateChoices.reference(for: root), !DuplicateSearchScope.contains(reference, in: path) {
            error = "Choose a folder containing the selected file, or switch to All duplicates first."
            return
        }
        duplicateChoices.scopeRoot = root
        duplicateChoices.scopePath = path
    }

    func chooseDuplicateReference() async {
        guard section == .duplicates, !working, !duplicateChoices.choosingFolder, supportsReferenceDuplicates,
              let root = status?.last?.root, let client else { return }
        let scope = duplicateChoices.scope(for: root) ?? root
        duplicateChoices.choosingFolder = true
        defer { duplicateChoices.choosingFolder = false }
        let panel = NSOpenPanel()
        panel.canChooseFiles = true; panel.canChooseDirectories = false; panel.canCreateDirectories = false
        panel.allowsMultipleSelection = false; panel.treatsFilePackagesAsDirectories = false
        panel.directoryURL = URL(fileURLWithPath: scope)
        panel.prompt = "Find copies of this file"
        panel.message = "Choose a local file from this scan (at least 1 MiB). Content will be checked when you start the search."
        guard await panel.begin() == .OK, let url = panel.url, self.client === client, supportsReferenceDuplicates,
              section == .duplicates, !working, status?.last?.root == root, (duplicateChoices.scope(for: root) ?? root) == scope else { return }
        guard let path = DuplicateSearchScope.pathInScan(url.path, root: scope) else {
            error = "Choose a file inside \(DiskFormat.locationName(scope)), or change the search folder first."
            return
        }
        duplicateChoices.referenceRoot = root; duplicateChoices.referencePath = path
    }
}
