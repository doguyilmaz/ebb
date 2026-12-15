import Foundation

public struct ServiceChange: Decodable, Sendable, Equatable {
    public let id: String
    public let action: String
    public let phase: String
    public let error: String?
    public let recovery: Bool?
    public let log: String?
    public init(id: String, action: String, phase: String, error: String? = nil, recovery: Bool? = nil, log: String? = nil) {
        self.id = id; self.action = action; self.phase = phase; self.error = error; self.recovery = recovery; self.log = log
    }

    public var isFinished: Bool { ["complete", "failed", "restored"].contains(phase) }

    public func interrupted(recovery: Bool) -> Self {
        Self(id: id, action: action, phase: "failed", error: "The service controller stopped before completing the change.", recovery: recovery, log: log)
    }

    public var summary: String {
        switch phase {
        case "queued", "preparing": "Preparing background service…"
        case "stopping": "Finishing the current service…"
        case "installing": action == "uninstall" ? "Turning off background service…" : "Starting background service…"
        case "verifying": "Checking background service…"
        case "restoring": "Restoring the previous setup…"
        case "restored": "Change didn't finish. Previous setup restored."
        case "complete":
            switch action {
            case "recover": "Previous background service restored."
            case "uninstall": "Background service is off."
            case "stop": "Background service paused."
            default: "Background service is ready."
            }
        case "failed": recovery == true ? "The previous setup needs recovery." : "Could not change the background service."
        default: "Changing background service…"
        }
    }
}
