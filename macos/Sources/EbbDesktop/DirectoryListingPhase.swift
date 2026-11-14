import EbbCore

enum DirectoryListingPhase {
    case idle
    case loading(key: String, previous: DirectoryResponse?)
    case loaded(key: String, response: DirectoryResponse)
    case failed(key: String, message: String)

    var response: DirectoryResponse? {
        switch self {
        case .loaded(_, let response): response
        case .loading(_, let previous): previous
        default: nil
        }
    }

    var isLoading: Bool { if case .loading = self { true } else { false } }
    var error: String? { if case .failed(_, let message) = self { message } else { nil } }
}
