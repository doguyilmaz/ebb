import EbbCore

enum DuplicateReviewReadiness {
    case notSearched, checking, engineUpgrade, olderResult, changed, ready

    init(checking: Bool, supported: Bool, result: DuplicateResult?, staleResultTime: String?) {
        guard let result else { self = .notSearched; return }
        if checking { self = .checking }
        else if !supported { self = .engineUpgrade }
        else if result.time == staleResultTime { self = .changed }
        else if result.verification != "stable-files-v1" { self = .olderResult }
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
        case .ready: "Files are checked again before removal."
        }
    }
}
