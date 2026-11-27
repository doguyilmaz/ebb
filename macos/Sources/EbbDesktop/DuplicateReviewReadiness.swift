import EbbCore

enum DuplicateReviewReadiness {
    case notSearched, checking, engineUpgrade, olderResult, changed, expired, ready
    case locationUnavailable

    init(checking: Bool, supported: Bool, result: DuplicateResult?, staleResultTime: String?,
         independentOwnerAvailable: Bool? = nil, locationUnavailable: Bool = false) {
        if locationUnavailable { self = .locationUnavailable; return }
        guard let result else { self = .notSearched; return }
        if checking { self = .checking }
        else if !supported { self = .engineUpgrade }
        else if independentOwnerAvailable == false { self = .expired }
        else if result.time == staleResultTime { self = .changed }
        else if result.verification != (independentOwnerAvailable == nil ? "stable-files-v1" : "owned-folder-v1") { self = .olderResult }
        else { self = .ready }
    }

    var canReview: Bool { self == .ready }
    var offersReconnect: Bool { self == .engineUpgrade }
    var message: String {
        switch self {
        case .notSearched: "Find matching files to get started."
        case .checking: "Checking file safeguards…"
        case .engineUpgrade: "Update the running ebb to review duplicate removal."
        case .olderResult: "Search again before reviewing these older results."
        case .changed: "Files changed. Search again before reviewing removal."
        case .expired: "Search this folder again before reviewing removal."
        case .locationUnavailable: "Check the scan location before reviewing these copies."
        case .ready: "Files are checked again before removal."
        }
    }
}
