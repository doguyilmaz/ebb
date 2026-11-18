import AppKit
import EbbCore
import UniformTypeIdentifiers

extension EbbStore {
    func chooseImageFolder(kind: ImageCatalogRequest.Kind? = nil) async {
        let mode: DuplicateMode = kind == .pdf ? .pdfs : .images
        let choices = mode == .pdfs ? pdfChoices : imageChoices
        let search = mode == .pdfs ? pdfSearch : imageSearch
        guard !working, !imageChoices.choosing, !pdfChoices.choosing, let client else { return }
        choices.choosing = true
        defer { choices.choosing = false }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.canCreateDirectories = false
        panel.allowsMultipleSelection = false; panel.treatsFilePackagesAsDirectories = false
        panel.directoryURL = choices.folder.map { URL(fileURLWithPath: $0) }
        panel.prompt = "Choose folder"
        panel.message = mode == .pdfs ? "Choose a local folder containing PDFs." : "Choose a local folder containing still images."
        guard await panel.begin() == .OK, let url = panel.url, self.client === client,
              section == .duplicates, duplicateMode == mode, !working else { return }
        await search.stop()
        guard self.client === client, !Task.isCancelled, section == .duplicates, duplicateMode == mode, !working else { return }
        choices.folder = url.path
        if let reference = choices.reference { choices.reference = DuplicateSearchScope.pathInScan(reference, root: url.path) }
        choices.selectedPath = nil; choices.previews.clear()
    }

    func chooseImageReference(kind: ImageCatalogRequest.Kind? = nil) async {
        let mode: DuplicateMode = kind == .pdf ? .pdfs : .images
        let choices = mode == .pdfs ? pdfChoices : imageChoices
        let search = mode == .pdfs ? pdfSearch : imageSearch
        let type = mode == .pdfs ? "PDF" : "image"
        guard !working, !imageChoices.choosing, !pdfChoices.choosing, let client, let folder = choices.folder else { return }
        choices.choosing = true
        defer { choices.choosing = false }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false; panel.canChooseFiles = true; panel.canCreateDirectories = false
        panel.allowsMultipleSelection = false; panel.allowedContentTypes = [mode == .pdfs ? .pdf : .image]
        panel.directoryURL = URL(fileURLWithPath: folder)
        panel.prompt = "Use reference \(type)"
        panel.message = "Choose a \(type) file inside the search folder."
        guard await panel.begin() == .OK, let url = panel.url, self.client === client,
              section == .duplicates, duplicateMode == mode, !working, choices.folder == folder else { return }
        guard let path = DuplicateSearchScope.pathInScan(url.path, root: folder) else {
            error = "Choose a \(type) file inside this folder, or change the folder first."
            return
        }
        await search.stop()
        guard self.client === client, !Task.isCancelled, section == .duplicates, duplicateMode == mode, !working, choices.folder == folder else { return }
        choices.reference = path; choices.selectedPath = nil; choices.previews.clear()
    }
}
