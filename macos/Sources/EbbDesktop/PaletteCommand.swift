import EbbCore

struct PaletteCommand: Identifiable {
    let id: String
    let title: String
    let symbol: String
    var hint = ""
    var keywords: [String] = []
    var group: PaletteGroup = .tasks
    let destination: PaletteDestination

    @MainActor static func scannedFile(_ item: FileItem, source: SavedScanSource) -> Self {
        Self(id: "path:" + item.path, title: item.name, symbol: item.kind == "dir" ? "folder" : "doc",
            hint: DiskFormat.parentLocation(item.path, relativeTo: source.scan?.root),
            group: .files, destination: .file(item, source))
    }

    var file: FileItem? {
        if case .file(let item, _) = destination { item } else { nil }
    }
}
