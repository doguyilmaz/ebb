import Foundation

extension Plan {
    private static let fractionalExpiry = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    private static let standardExpiry = Date.ISO8601FormatStyle()
    public var expirationDate: Date? {
        (try? Self.fractionalExpiry.parse(expires)) ?? (try? Self.standardExpiry.parse(expires))
    }

    public var isUnexpired: Bool {
        // A legacy display string cannot authorize a review.
        expirationDate.map { $0 > Date() } ?? false
    }
}
