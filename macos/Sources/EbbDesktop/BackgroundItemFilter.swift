import EbbRuntime

enum BackgroundItemFilter: String, CaseIterable {
    case all, personal, review
    var title: String {
        switch self {
        case .all: "All items"
        case .personal: "Yours"
        case .review: "Review"
        }
    }
    func includes(_ item: BackgroundItem) -> Bool {
        switch self {
        case .all: true
        case .personal: item.scope == .userAgents
        case .review: item.status.needsReview || item.referencesMultipleApps || item.hasAmbiguousAppAssociation
        }
    }
}
