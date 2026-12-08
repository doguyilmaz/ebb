enum CleanupReviewAvailability: Equatable {
    case available
    case preparing
    case busy
    case reading
    case needsRead
    case unconnected
    case locationUnavailable(SavedLocationIssue)
    case checkingLocation

    @MainActor init(store: EbbStore) {
        if let issue = store.currentSavedLocationIssue {
            self = .locationUnavailable(issue)
            return
        }
        if store.liveScan.checkingSavedLocation {
            self = .checkingLocation
            return
        }
        if store.client == nil {
            self = .unconnected
        } else if store.loading {
            self = .reading
        } else if !store.canReviewCleanupFindings {
            self = .needsRead
        } else if store.currentCleanupReviewPreparation != nil {
            self = .preparing
        } else {
            self = store.working ? .busy : .available
        }
    }

    var locationIssue: SavedLocationIssue? {
        if case .locationUnavailable(let issue) = self { return issue }
        return nil
    }

    var waitingTitle: String? {
        switch self {
        case .busy: "Paused"
        case .reading: "Reading items…"
        case .checkingLocation: "Checking location…"
        default: nil
        }
    }

    var summaryLabel: String {
        switch self {
        case .available: "Ready to clean up"
        case .preparing: "Preparing"
        case .busy: "Paused"
        case .reading, .needsRead: "Previous suggestions"
        case .unconnected, .locationUnavailable: "Saved suggestions"
        case .checkingLocation: "Checking the scan location"
        }
    }

    var summaryHint: String {
        switch self {
        case .available: "You see every affected file and confirm before anything is removed."
        case .preparing: "The next step shows each location and what happens to it."
        case .busy: "You can inspect items while the current operation finishes."
        case .reading, .needsRead: "Ebb needs the current list before it can check the affected files."
        case .unconnected: "Connect to check the affected files."
        case .locationUnavailable(let issue): issue.cleanupRecoveryAdvice
        case .checkingLocation: "Your selection stays available while ebb verifies the location."
        }
    }
}
