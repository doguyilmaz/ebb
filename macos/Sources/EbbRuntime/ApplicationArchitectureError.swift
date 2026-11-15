import Foundation

public enum ApplicationArchitectureError: Error, Sendable {
    case unavailable, changed, unsupported, malformed
}
