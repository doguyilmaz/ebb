public enum BackgroundReferenceSource: Sendable, Hashable {
    case program
    case argument
    case associatedIdentifier

    public var title: String {
        switch self {
        case .program: "Program inside this app"
        case .argument: "App mentioned in arguments"
        case .associatedIdentifier: "Declared app association"
        }
    }

    public var explanation: String {
        switch self {
        case .program: "The configured program path is inside this app bundle. The path alone does not establish who owns the configuration."
        case .argument: "An argument refers to this app. It may be an input to another program; this is not proof of ownership."
        case .associatedIdentifier: "The configuration declares a bundle identifier that macOS resolved to this app. The declaration is not verified ownership."
        }
    }
}
