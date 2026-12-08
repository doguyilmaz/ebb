enum PaletteScope: String, CaseIterable, Identifiable {
    case all = "All", tasks = "Tasks", files = "Files", places = "Pages & disks"
    var id: Self { self }
    var searchesFiles: Bool { self == .all || self == .files }

    func includes(_ group: PaletteGroup) -> Bool {
        switch self {
        case .all: true
        case .tasks: group == .tasks
        case .files: group == .files
        case .places: group == .pages || group == .disks
        }
    }

    var placeholder: String {
        switch self {
        case .all: "Search tasks and files"
        case .tasks: "What would you like to do?"
        case .files: "Find a scanned file or folder"
        case .places: "Find a page or disk"
        }
    }
}
