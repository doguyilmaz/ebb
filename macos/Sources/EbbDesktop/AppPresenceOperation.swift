enum AppPresenceOperation: Equatable, Sendable {
    case refresh, keepAlive, dismiss(String)
}
