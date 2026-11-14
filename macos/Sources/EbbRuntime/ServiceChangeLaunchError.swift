import Foundation

public enum ServiceChangeLaunchError: LocalizedError {
    case busy, sampleWorkspace, timedOut, invalidResponse, failed(String)

    public var errorDescription: String? {
        switch self {
        case .busy: "A background service change is already starting."
        case .sampleWorkspace: "Service changes are unavailable in the sample workspace."
        case .timedOut: "The service controller did not answer. Check the change log before trying again."
        case .invalidResponse: "The service controller returned an unreadable response."
        case .failed(let detail): detail.isEmpty ? "Could not start the service change." : detail
        }
    }
}
