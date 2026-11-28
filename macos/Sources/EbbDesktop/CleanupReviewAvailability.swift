enum CleanupReviewAvailability: Equatable {
    case available
    case preparing
    case busy
    case reading
    case needsRead
    case unconnected
    case locationUnavailable

    @MainActor init(store: EbbStore) {
        if store.currentSavedLocationIssue != nil {
            self = .locationUnavailable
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

    var waitingTitle: String? {
        switch self {
        case .busy: "Review paused"
        case .reading: "Reading items…"
        default: nil
        }
    }

    var summaryLabel: String {
        switch self {
        case .available: "Available to review"
        case .preparing: "Reviewable items"
        case .busy: "Review is paused"
        case .reading, .needsRead: "Previous suggestions"
        case .unconnected, .locationUnavailable: "Saved suggestions"
        }
    }

    var summaryHint: String {
        switch self {
        case .available: "A review lists the affected files and each proposed change."
        case .preparing: "The review will show each location and its action."
        case .busy: "You can inspect items while the current operation finishes."
        case .reading, .needsRead: "Ebb needs the current list before it can check the affected files."
        case .unconnected: "Connect to check the affected files."
        case .locationUnavailable: "Choose a location and scan again to review these suggestions."
        }
    }
}
