import EbbCore

enum DirectoryListing {
    case live(DirectoryResponse)
    case scanned(ChildrenResponse)

    var path: String {
        switch self {
        case .live(let response): response.path
        case .scanned(let response): response.path
        }
    }

    var items: [FileItem] {
        switch self {
        case .live(let response): response.items
        case .scanned(let response): response.items
        }
    }
}
