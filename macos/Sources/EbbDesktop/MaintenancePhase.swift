import Foundation

enum MaintenancePhase: Sendable, Equatable {
    case idle, running, stopping, completed(Date), stopped, failed(String)

    var message: String {
        switch self {
        case .idle: "Use this when Finder thumbnails or Quick Look previews are missing or out of date."
        case .running: "Refreshing generated previews…"
        case .stopping: "Stopping the refresh…"
        case .completed: "Refresh requested. Finder recreates previews as you use them."
        case .stopped: "Refresh stopped. Requests already sent to macOS may still take effect."
        case .failed(let message): message
        }
    }

    var isRunning: Bool {
        switch self { case .running, .stopping: true; default: false }
    }
}
