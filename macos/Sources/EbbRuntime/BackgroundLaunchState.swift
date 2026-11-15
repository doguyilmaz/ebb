import Foundation

public struct BackgroundLaunchState: Equatable, Sendable {
    public let loaded: Bool
    public let startupAllowed: Bool
    public let checkedAt: Date
    let registration: Data?
    public var title: String {
        if !startupAllowed { return loaded ? "Startup paused · still loaded" : "Paused for your account" }
        return loaded ? "Loaded by macOS" : "Not loaded · startup allowed"
    }
    func matches(_ other: BackgroundLaunchState) -> Bool {
        loaded == other.loaded && startupAllowed == other.startupAllowed && registration == other.registration
    }
}
