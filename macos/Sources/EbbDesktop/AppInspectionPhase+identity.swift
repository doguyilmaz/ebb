import EbbCore

extension AppInspectionPhase {
    func identity(for app: ApplicationMetadata) -> ApplicationIdentityObservation {
        guard path == app.path else { return .notChecked(app) }
        switch self {
        case .ready(let ready): return .checked(ready.report)
        case .refreshing(let ready), .expired(let ready), .refreshFailed(let ready, _): return .previous(ready.report)
        default: return .notChecked(app)
        }
    }
}
