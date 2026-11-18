import Foundation

public enum BackgroundControlError: LocalizedError, Sendable {
    case unavailable, demo, busy, timedOut, outputLimit, processUnavailable, staleReview, unsupported, protectedHelper, unknownContext, unknownState, configurationChanged, outcomeUnconfirmed
    case commandFailed(String, Int32), partialChange(String)
    case duplicateLabel(String), labelCheckIncomplete
    public var errorDescription: String? {
        switch self {
        case .unavailable: "Helper controls must run as your regular Mac account."
        case .demo: "Helper controls are unavailable in Demo."
        case .busy: "Another helper operation is still settling."
        case .timedOut: "The helper request took too long and was stopped. Earlier startup changes may remain. Check its status again."
        case .outputLimit: "macOS returned more helper information than ebb can read safely. Check the helper again before making changes."
        case .processUnavailable: "The helper control request couldn’t be started."
        case .staleReview: "The helper or its macOS registration changed. Check its status and review again."
        case .unsupported: "This configuration can’t be managed here. Inspect its location or use Login Items settings. System services stay unchanged."
        case .protectedHelper: "This service uses an Apple or ebb identifier. Manage it outside this screen."
        case .unknownContext: "The current GUI service session couldn’t be verified."
        case .unknownState: "The helper’s registration or startup setting couldn’t be read completely. Check again before changing it."
        case .duplicateLabel(let path): "Another LaunchAgent plist declares this service label. Controls are unavailable.\n\n\(path)"
        case .labelCheckIncomplete: "Some LaunchAgent configurations couldn’t be checked for this label. Check again before making changes."
        case .configurationChanged: "The helper’s configuration changed while it was being read. Check again."
        case .outcomeUnconfirmed: "macOS finished the requests, but the requested helper state wasn’t confirmed. Check its status again. Completed changes may remain."
        case .commandFailed(let stage, let code): "macOS couldn’t finish \(stage) (code \(code)). Check the helper again; completed changes may remain."
        case .partialChange(let detail): "A helper step finished before the request stopped; startup settings may have changed. Check the helper again before retrying.\n\n" + detail
        }
    }
}
