import Foundation

public enum EbbClientError: Error, Sendable, LocalizedError, Equatable {
    case invalidEndpoint
    case invalidToken
    case transport(URLError)
    case http(status: Int, message: String, code: String?)
    case invalidResponse
    case decoding(String)

    public var errorDescription: String? {
        switch self {
        case .invalidEndpoint:
            return "Invalid local ebb connection"
        case .invalidToken:
            return "ebb token is empty"
        case let .transport(error):
            return error.localizedDescription
        case let .http(_, message, _):
            return message
        case .invalidResponse:
            return "ebb returned an invalid response"
        case let .decoding(message):
            return "ebb response could not be decoded: \(message)"
        }
    }
}
