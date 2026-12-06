import EbbRuntime

extension MaintenancePhase {
    func message(for kind: MaintenanceKind) -> String {
        guard kind == .spotlightSearch else{return message}
        return switch self {
        case .idle:"Choose the folder whose files are missing or out of date in search."
        case .running:"Requesting a folder search refresh…"
        case .stopping:"Stopping the request…"
        case .completed:"Refresh requested. Spotlight may continue working in the background."
        case .stopped:"Request stopped. Work already accepted by Spotlight may continue."
        case .failed(let message):message
        }
    }
}
