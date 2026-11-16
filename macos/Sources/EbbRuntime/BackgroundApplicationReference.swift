/// An observed configuration reference, never ownership or removal/control authority.
public enum BackgroundApplicationReference: Sendable, Equatable, Hashable {
    case program(applicationPath: String)
    case argument(applicationPath: String)
    case association(identifier: String, resolvedPath: String?)

    public var applicationPath: String? {
        switch self {
        case .program(let path), .argument(let path): path
        case .association(_, let path): path
        }
    }

    public var source: BackgroundReferenceSource {
        switch self {
        case .program: .program
        case .argument: .argument
        case .association: .associatedIdentifier
        }
    }

    public var declaredIdentifier: String? {
        if case .association(let identifier, _) = self { return identifier }
        return nil
    }

    public var explanation: String {
        if case .association(_, nil) = self {
            return "The configuration declares this bundle identifier, but macOS did not resolve an app location. The app may be unavailable or elsewhere; this does not establish ownership or a leftover."
        }
        return source.explanation
    }
}
