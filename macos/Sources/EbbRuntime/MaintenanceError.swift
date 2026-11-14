import Foundation

public enum MaintenanceError: Error, LocalizedError, Sendable, Equatable {
    case demo, busy, unavailable, launchFailed, failed(Int32), timedOut

    public var errorDescription: String? {
        switch self {
        case .demo: "Maintenance is preview-only in Demo."
        case .busy: "A maintenance task is already running."
        case .unavailable: "This macOS maintenance tool is unavailable."
        case .launchFailed: "macOS could not start the preview refresh."
        case .failed: "macOS could not finish refreshing previews. Try again later."
        case .timedOut: "The preview refresh took too long and was stopped. Try again later."
        }
    }
}
