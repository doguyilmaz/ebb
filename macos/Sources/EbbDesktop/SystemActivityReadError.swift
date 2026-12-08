import Foundation

enum SystemActivityReadError: LocalizedError {
    case unavailable, invalidSample
    var errorDescription: String? {
        switch self {
        case .unavailable: "macOS isn’t providing activity readings right now. Try again in a moment."
        case .invalidSample: "This activity reading couldn’t be used. Try starting a new reading."
        }
    }
}
