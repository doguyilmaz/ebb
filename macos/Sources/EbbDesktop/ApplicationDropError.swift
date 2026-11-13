import Foundation

enum ApplicationDropError: LocalizedError, Sendable {
    case unreadable
    var errorDescription: String? { "This application could not be read. Use Choose app to select it instead." }
}
