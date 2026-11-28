import AppKit

extension EbbStore {
    func chooseDuplicateFolder() async {
        guard section == .duplicates, !working, !duplicateChoices.choosingFolder,
              let client, supportsFolderDuplicates || status?.last?.root != nil else { return }
        let root = status?.last?.root, originalFolder = duplicateChoices.independentFolder
        let contextRoot = duplicateContextRoot
        duplicateChoices.choosingFolder = true
        defer { duplicateChoices.choosingFolder = false }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.canCreateDirectories = false
        panel.allowsMultipleSelection = false; panel.treatsFilePackagesAsDirectories = false
        panel.directoryURL = duplicateSearchPath.map { URL(fileURLWithPath: $0) }
        panel.prompt = "Choose folder"
        panel.message = supportsFolderDuplicates ? "Find identical files in this folder. Your disk scan stays as it is." : "Choose a folder from this scan. Update the running ebb to search other folders directly."
        guard await panel.begin() == .OK, let url = panel.url, self.client === client,
              section == .duplicates, !working, status?.last?.root == root, duplicateChoices.independentFolder == originalFolder else { return }
        // This is a presentation boundary only. The engine resolves the path
        // against its inventory/provenance policy and is the authority for admitting work.
        let selected = supportsFolderDuplicates ? url.path : root.flatMap { DuplicateSearchScope.pathInScan(url.path, root: $0) }
        guard let path = selected else {
            error = "Choose a folder inside \(DiskFormat.locationName(root ?? "this scan")), or scan the other location first."
            return
        }
        let wasDisconnected = duplicateChoices.independentFolderDisconnected
        let reference = wasDisconnected ? nil : duplicateChoices.reference(for: contextRoot)
        if let reference, !DuplicateSearchScope.contains(reference, in: path) {
            error = "Choose a folder containing the selected file, or switch to All duplicates first."
            return
        }
        if supportsFolderDuplicates {
            await folderDuplicateSearch.stop()
            guard self.client === client, section == .duplicates, !Task.isCancelled,
                  duplicateChoices.independentFolder == originalFolder,
                  duplicateChoices.independentFolderDisconnected == wasDisconnected else { return }
            guard case .idle = folderDuplicateSearch.phase else {
                error = "The earlier folder search could not be retired. Reconnect and choose the folder again."
                return
            }
            duplicateChoices.chooseIndependentFolder(path)
            duplicateChoices.referenceRoot = path; duplicateChoices.referencePath = reference
        } else {
            duplicateChoices.scopeRoot = root
            duplicateChoices.scopePath = path
        }
    }

    func chooseDuplicateReference() async {
        guard section == .duplicates, !working, !duplicateChoices.choosingFolder, duplicateReferenceSupported,
              let root = duplicateContextRoot, let client else { return }
        let scope = duplicateSearchPath ?? root
        duplicateChoices.choosingFolder = true
        defer { duplicateChoices.choosingFolder = false }
        let panel = NSOpenPanel()
        panel.canChooseFiles = true; panel.canChooseDirectories = false; panel.canCreateDirectories = false
        panel.allowsMultipleSelection = false; panel.treatsFilePackagesAsDirectories = false
        panel.directoryURL = URL(fileURLWithPath: scope)
        panel.prompt = "Find copies of this file"
        if duplicateChoices.independentFolder != nil, engineCapabilities.contains("small-folder-reference-duplicates-v1") {
            panel.message = "Choose a nonempty local file. ebb checks files of the same size for exact copies."
        } else {
            panel.message = "Choose a local file in this folder (at least 1 MiB). Content will be checked when you start the search."
        }
        guard await panel.begin() == .OK, let url = panel.url, self.client === client, duplicateReferenceSupported,
              section == .duplicates, !working, duplicateContextRoot == root, duplicateSearchPath == scope else { return }
        guard let path = DuplicateSearchScope.pathInScan(url.path, root: scope) else {
            error = "Choose a file inside \(DiskFormat.locationName(scope)), or change the search folder first."
            return
        }
        duplicateChoices.referenceRoot = root; duplicateChoices.referencePath = path
    }
}
