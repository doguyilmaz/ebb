import Foundation

public enum MaintenanceError: Error, LocalizedError, Sendable, Equatable {
    case demo, busy, unavailable, launchFailed, failed(Int32), timedOut, folderUnavailable, folderChanged
    public var errorDescription: String? {
        switch self {
        case .demo:"Maintenance is preview-only in Demo."
        case .busy:"A maintenance task is already running."
        case .unavailable:"This macOS maintenance tool is unavailable."
        case .launchFailed:"macOS could not start this maintenance request."
        case .failed(let code):"macOS did not complete the maintenance request (exit \(code)). Try again later."
        case .timedOut:"The maintenance request took too long and was stopped. Requests already sent to macOS may still take effect."
        case .folderUnavailable:"This folder could not be read. Choose an accessible folder and try again."
        case .folderChanged:"The reviewed folder changed or can no longer be accessed. Choose it again before refreshing search."
        }
    }
}
