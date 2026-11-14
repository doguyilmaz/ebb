import Foundation

enum InsightsReadPhase: Equatable {
    case unloaded, loading, ready, failed(String)
    var isLoading: Bool { self == .loading }
    var error: String? { if case .failed(let message) = self { return message }; return nil }
}
