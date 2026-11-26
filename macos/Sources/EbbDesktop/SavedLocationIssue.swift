enum SavedLocationIssue: Equatable {
    case unmounted(String)
    case unavailable(String)
    case changed(String)

    var root: String {
        switch self {
        case .unmounted(let root), .unavailable(let root), .changed(let root): root
        }
    }

    var title: String {
        switch self {
        case .unmounted: "Scan location disconnected"
        case .unavailable: "Scan location unavailable"
        case .changed: "Scan location changed"
        }
    }

    var canRecheck: Bool {
        switch self {
        case .unmounted, .unavailable: true
        case .changed: false
        }
    }
}
