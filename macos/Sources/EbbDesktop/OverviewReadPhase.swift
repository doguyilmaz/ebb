enum OverviewReadPhase: Equatable {
    case pending, ready, failed(String)

    var error: String? {
        if case .failed(let message) = self { return message }
        return nil
    }
}
