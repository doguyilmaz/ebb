import EbbCore

/// App metadata and signing/group details always come from one observation.
enum ApplicationIdentityObservation {
    case notChecked(ApplicationMetadata)
    case checked(ApplicationInspectionReport)
    case previous(ApplicationInspectionReport)
    var app: ApplicationMetadata {
        switch self { case .notChecked(let app): app; case .checked(let report), .previous(let report): report.application }
    }
    var signature: ApplicationSignature? {
        switch self { case .notChecked: nil; case .checked(let report), .previous(let report): report.signature }
    }
    var components: ApplicationEmbeddedComponents? {
        switch self { case .notChecked: nil; case .checked(let report), .previous(let report): report.components }
    }
    var steamShortcut: ApplicationSteamShortcut? {
        switch self { case .notChecked: nil; case .checked(let report), .previous(let report): report.steamShortcut }
    }
    var otherInstallations: [ApplicationRelatedMatch] {
        switch self { case .notChecked: []; case .checked(let report), .previous(let report): report.otherInstallations }
    }
    var isPrevious: Bool { if case .previous = self { true } else { false } }
    var wasChecked: Bool { if case .notChecked = self { false } else { true } }
}
