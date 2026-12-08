import Foundation

extension ApplicationPresenceCandidate {
    public var detectedDate: Date? { Self.parsePresenceDate(detected) }
    public var expiryDate: Date? { Self.parsePresenceDate(expires) }
    private static func parsePresenceDate(_ value: String) -> Date? {
        (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(value)) ?? (try? Date.ISO8601FormatStyle().parse(value))
    }
}
