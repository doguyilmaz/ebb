enum AppBackgroundReferenceContext {
    case installed
    case earlier(identifier: String)

    var historicalIdentifier: String? {
        if case .earlier(let identifier) = self { return identifier }
        return nil
    }

    var title: String {
        switch self {
        case .installed: "Background helpers"
        case .earlier: "Earlier app references"
        }
    }

    var explanation: String {
        switch self {
        case .installed: "References explain a connection, not ownership. Removal selection stays unchanged."
        case .earlier: "Matches the earlier path or declared identifier. Other app copies may share it; file choices stay unchanged."
        }
    }
}
