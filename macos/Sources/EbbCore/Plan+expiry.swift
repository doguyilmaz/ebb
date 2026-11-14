import Foundation

extension Plan {
    private static let fractionalExpiry = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    private static let standardExpiry = Date.ISO8601FormatStyle()
    public var isUnexpired: Bool {
        // Decoding accepts legacy display strings; an unreadable expiry must
        // not make an old review executable in the native UI.
        guard let date = (try? Self.fractionalExpiry.parse(expires)) ?? (try? Self.standardExpiry.parse(expires)) else { return false }
        return date > Date()
    }
}
