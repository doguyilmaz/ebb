/// An observed configuration reference, never ownership or removal/control authority.
public enum BackgroundApplicationReference: Sendable, Equatable, Hashable {
    case program(applicationPath: String)
    case argument(applicationPath: String)
    case association(identifier: String, resolvedPath: String?)
    case ambiguousAssociation(identifier: String, candidatePaths: [String], hasMore: Bool)

    private var hasAdditionalCandidates: Bool {
        if case .ambiguousAssociation(_, _, let hasMore) = self { return hasMore }
        return false
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.source == rhs.source && lhs.declaredIdentifier == rhs.declaredIdentifier &&
            lhs.hasAdditionalCandidates == rhs.hasAdditionalCandidates &&
            lhs.applicationPaths.elementsEqual(rhs.applicationPaths) { $0.utf8.elementsEqual($1.utf8) }
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(source)
        hasher.combine(declaredIdentifier)
        hasher.combine(hasAdditionalCandidates)
        for var path in applicationPaths {
            path.withUTF8 { hasher.combine(bytes: .init($0)) }
        }
    }

    public var applicationPath: String? {
        switch self {
        case .program(let path), .argument(let path): path
        case .association(_, let path): path
        case .ambiguousAssociation: nil
        }
    }

    public var applicationPaths: [String] {
        if case .ambiguousAssociation(_, let paths, _) = self { return paths }
        return applicationPath.map { [$0] } ?? []
    }

    public var source: BackgroundReferenceSource {
        switch self {
        case .program: .program
        case .argument: .argument
        case .association: .associatedIdentifier
        case .ambiguousAssociation: .ambiguousIdentifier
        }
    }

    public var declaredIdentifier: String? {
        switch self {
        case .association(let identifier, _), .ambiguousAssociation(let identifier, _, _): identifier
        case .program, .argument: nil
        }
    }

    public var explanation: String {
        if case .association(_, nil) = self {
            return "The configuration declares this bundle identifier, but macOS did not resolve an app location. The app may be unavailable or elsewhere; this does not establish ownership or a leftover."
        }
        return source.explanation
    }
}
