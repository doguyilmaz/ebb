import AppKit
import UniformTypeIdentifiers

extension EbbStore {
    func chooseImageFolder() async {
        guard !working, !imageChoices.choosing, let client else { return }
        imageChoices.choosing = true
        defer { imageChoices.choosing = false }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.canCreateDirectories = false
        panel.allowsMultipleSelection = false; panel.treatsFilePackagesAsDirectories = false
        panel.directoryURL = imageChoices.folder.map { URL(fileURLWithPath: $0) }
        panel.prompt = "Choose image folder"
        panel.message = "Compare images in a local folder. Nothing is moved or removed."
        guard await panel.begin() == .OK, let url = panel.url, self.client === client,
              section == .duplicates, duplicateMode == .images, !working else { return }
        await imageSearch.stop()
        guard self.client === client, !Task.isCancelled, section == .duplicates, duplicateMode == .images, !working else { return }
        imageChoices.folder = url.path
        if let reference = imageChoices.reference { imageChoices.reference = DuplicateSearchScope.pathInScan(reference, root: url.path) }
        imageChoices.selectedPath = nil; imageChoices.previews.clear()
    }

    func chooseImageReference() async {
        guard !working, !imageChoices.choosing, let client, let folder = imageChoices.folder else { return }
        imageChoices.choosing = true
        defer { imageChoices.choosing = false }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false; panel.canChooseFiles = true; panel.canCreateDirectories = false
        panel.allowsMultipleSelection = false; panel.allowedContentTypes = [.image]
        panel.directoryURL = URL(fileURLWithPath: folder)
        panel.prompt = "Use reference image"
        panel.message = "Choose a still image inside this folder. ebb will order the other images by resemblance."
        guard await panel.begin() == .OK, let url = panel.url, self.client === client,
              section == .duplicates, duplicateMode == .images, !working, imageChoices.folder == folder else { return }
        guard let path = DuplicateSearchScope.pathInScan(url.path, root: folder) else {
            error = "Choose an image inside this folder, or change the folder first."
            return
        }
        await imageSearch.stop()
        guard self.client === client, !Task.isCancelled, section == .duplicates, duplicateMode == .images, !working, imageChoices.folder == folder else { return }
        imageChoices.reference = path; imageChoices.selectedPath = nil; imageChoices.previews.clear()
    }
}
