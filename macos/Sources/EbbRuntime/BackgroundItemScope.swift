import Foundation

public enum BackgroundItemScope: String, CaseIterable, Sendable, Identifiable {
    case userAgents, sharedAgents, systemDaemons
    public var id: Self { self }
    public var title: String {
        switch self {
        case .userAgents: "Your account"
        case .sharedAgents: "All users"
        case .systemDaemons: "System service"
        }
    }
    func directory(home: URL) -> URL {
        switch self {
        case .userAgents: home.appendingPathComponent("Library/LaunchAgents", isDirectory: true)
        case .sharedAgents: URL(fileURLWithPath: "/Library/LaunchAgents", isDirectory: true)
        case .systemDaemons: URL(fileURLWithPath: "/Library/LaunchDaemons", isDirectory: true)
        }
    }
}
