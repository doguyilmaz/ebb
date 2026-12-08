import Foundation

public enum ApplicationLibraryWatchError: LocalizedError, Sendable {
    case locations, unavailable
    public var errorDescription: String? {
        switch self {
        case .locations: "These application locations can’t be watched. Refresh the library manually."
        case .unavailable: "Automatic library refresh is unavailable. You can still refresh manually."
        }
    }
}
