import Foundation

enum PathDetailReadError: LocalizedError {
    case otherLocation

    var errorDescription: String? {
        "The background service returned information for a different location. Try again."
    }
}
