import EbbCore

extension AppInspectionPhase {
    func identity(for app: ApplicationMetadata) -> ApplicationIdentityObservation {
        guard FilePathKey.matches(path, app.path) else { return .notChecked(app) }
        if let ready { return .checked(ready.report) }
        if let displayed { return .previous(displayed.report) }
        return .notChecked(app)
    }
}
