import Foundation

@MainActor
enum DiskFormat {
    static func bytes<T: BinaryInteger>(_ count: T) -> String {
        count == 0 ? "0 B" : ByteCountFormatter.string(fromByteCount: Int64(clamping: count), countStyle: .decimal)
    }

    private static let countDisplay: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .decimal
        formatter.includesUnit = false
        formatter.allowsNonnumericFormatting = false
        return formatter
    }()
    private static let unitDisplay: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .decimal
        formatter.includesCount = false
        formatter.allowsNonnumericFormatting = false
        return formatter
    }()
    static func byteNumber(_ count: UInt64) -> String { count == 0 ? "0" : countDisplay.string(fromByteCount: Int64(clamping: count)) }
    static func byteUnit(_ count: UInt64) -> String { count == 0 ? "B" : unitDisplay.string(fromByteCount: Int64(clamping: count)) }

    private static let fractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
    private static let standard = ISO8601DateFormatter()
    private static let display: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    static func parsedDate(_ value: String) -> Date? {
        fractional.date(from: value) ?? standard.date(from: value)
    }

    static func timestamp(_ value: String?) -> Double {
        guard let value, let date = fractional.date(from: value) ?? standard.date(from: value) else { return Date().timeIntervalSince1970 }
        return date.timeIntervalSince1970
    }

    static func date(_ value: String) -> String {
        guard let date = fractional.date(from: value) ?? standard.date(from: value) else { return value }
        return display.string(from: date)
    }

    private static let fileDisplay: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.doesRelativeDateFormatting = true
        return formatter
    }()

    private static let scanDisplay: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .medium
        formatter.doesRelativeDateFormatting = true
        return formatter
    }()

    static func scanTime(_ value: String) -> String {
        guard let date = fractional.date(from: value) ?? standard.date(from: value) else { return value }
        return scanDisplay.string(from: date)
    }

    static func locationName(_ path: String) -> String {
        path.isEmpty || path == "/" || path == "/System/Volumes/Data" ? "This Mac" : URL(fileURLWithPath: path).lastPathComponent
    }

    static func fileDate(_ value: Int64) -> String {
        value > 0 ? fileDisplay.string(from: Date(timeIntervalSince1970: Double(value))) : "—"
    }

    static func query(_ path: String, _ values: [String: String]) -> String {
        var url = URLComponents()
        url.path = path
        url.queryItems = values.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        // Go treats '+' as a space in a query. A literal plus in a filename must survive.
        url.percentEncodedQuery = url.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return url.string ?? path
    }
}
