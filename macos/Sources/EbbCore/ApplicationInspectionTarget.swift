public enum ApplicationInspectionTarget: Sendable, Equatable {
    case installed(path: String, additionalPaths: [String])
    case observed(ApplicationPresenceSelection)
}
