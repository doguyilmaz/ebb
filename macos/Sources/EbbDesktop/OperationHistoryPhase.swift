enum OperationHistoryPhase: Equatable {
    case idle
    case refreshing
    case loadingOlder
    case failed(String, needsRefresh: Bool)
    var loading: Bool { self == .refreshing || self == .loadingOlder }
    var isFailure: Bool { if case .failed = self { return true }; return false }
    var needsRefresh: Bool { if case .failed(_, needsRefresh: true) = self { return true }; return false }
}
