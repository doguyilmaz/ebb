import Foundation

@MainActor
enum DiskFormat {
    private static let byteDisplay: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .decimal
        return formatter
    }()

    static func bytes<T: BinaryInteger>(_ count: T) -> String {
        guard let signed = Int64(exactly: count) else { return exabytes(Double(count)) }
        return signed == 0 ? "0 B" : byteDisplay.string(fromByteCount: signed)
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
    static func byteNumber(_ count: UInt64) -> String {
        guard let signed = Int64(exactly: count) else { return exabyteNumber(Double(count)) }
        return signed == 0 ? "0" : countDisplay.string(fromByteCount: signed)
    }

    static func byteUnit(_ count: UInt64) -> String {
        // UInt64's upper half still uses the same decimal exabyte unit.
        count == 0 ? "B" : unitDisplay.string(fromByteCount: Int64(exactly: count) ?? .max)
    }

    static func axisBytes(_ count: Double) -> String {
        guard count.isFinite else { return "—" }
        guard let signed = Int64(exactly: count.rounded(.towardZero)) else { return exabytes(count) }
        return bytes(signed)
    }

    private static func exabyteNumber(_ count: Double) -> String {
        // Round only for presentation; never truncate the underlying unsigned count.
        (count / 1e18).formatted(.number.precision(.fractionLength(0...2)))
    }

    private static func exabytes(_ count: Double) -> String {
        guard count.isFinite else { return "—" }
        return exabyteNumber(count) + " " + unitDisplay.string(fromByteCount: .max)
    }

    private static let fractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
    private static let standard = ISO8601DateFormatter()
    // A configured DateFormatter may be read from any thread.
    private nonisolated(unsafe) static let display: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()
    private nonisolated(unsafe) static let displayWithSeconds: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .medium
        return formatter
    }()
    private nonisolated(unsafe) static let dayDisplay: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter
    }()
    private nonisolated(unsafe) static let shortDayDisplay: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .none
        return formatter
    }()
    private static let timeDisplay: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }()

    // The timeline and both scan menus walk the same timestamps in succession.
    private static var parsedDates: [String: Date] = [:]

    static func parsedDate(_ value: String) -> Date? {
        if let date = parsedDates[value] { return date }
        let parsed = (value.contains(".") ? fractional.date(from: value) : nil) ?? standard.date(from: value) ?? fractional.date(from: value)
        if let parsed, value.utf8.count <= 64 {
            if parsedDates.count >= 512 { parsedDates.removeAll(keepingCapacity: true) }
            parsedDates[value] = parsed
        }
        return parsed
    }

    static func timestamp(_ value: String?) -> Double {
        guard let value, let date = parsedDate(value) else { return Date().timeIntervalSince1970 }
        return date.timeIntervalSince1970
    }

    static func date(_ value: String) -> String { parsedDate(value).map(date) ?? value }
    nonisolated static func date(_ value: Date) -> String { display.string(from: value) }

    static func dateWithSeconds(_ value: String) -> String { parsedDate(value).map(dateWithSeconds) ?? value }
    nonisolated static func dateWithSeconds(_ value: Date) -> String { displayWithSeconds.string(from: value) }

    static func day(_ value: String) -> String { parsedDate(value).map(day) ?? value }
    nonisolated static func day(_ value: Date) -> String { dayDisplay.string(from: value) }
    nonisolated static func shortDay(_ value: Date) -> String { shortDayDisplay.string(from: value) }

    static func shortTime(_ value: String) -> String {
        guard let date = parsedDate(value) else { return "" }
        return timeDisplay.string(from: date)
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
        guard let date = parsedDate(value) else { return value }
        return scanDisplay.string(from: date)
    }

    static func locationName(_ path: String) -> String {
        path.isEmpty || path == "/" || path == "/System/Volumes/Data" ? "This Mac" : (path as NSString).lastPathComponent
    }

    static func parentLocation(_ path: String, relativeTo root: String?) -> String {
        let parent = (path as NSString).deletingLastPathComponent
        guard let root, root.hasPrefix("/") else { return parent }
        var normalizedRoot = root
        while normalizedRoot.count > 1 && normalizedRoot.hasSuffix("/") { normalizedRoot.removeLast() }
        if parent == normalizedRoot { return (parent as NSString).lastPathComponent.isEmpty ? "/" : (parent as NSString).lastPathComponent }
        let prefix = normalizedRoot == "/" ? "/" : normalizedRoot + "/"
        guard parent.hasPrefix(prefix) else { return parent }
        return String(parent.dropFirst(prefix.count)).replacingOccurrences(of: "/", with: " › ")
    }

    static func comparisonFolder(for path: String, comparedWith otherPath: String) -> (summary: String, branch: String)? {
        let folders = (path as NSString).deletingLastPathComponent.split(separator: "/")
        let otherFolders = (otherPath as NSString).deletingLastPathComponent.split(separator: "/")
        guard folders != otherFolders, let last = folders.last else { return nil }
        let equalTail = zip(folders.reversed(), otherFolders.reversed()).prefix { $0.0 == $0.1 }.count
        guard equalTail > 0, equalTail < folders.count else { return nil }
        let branch = String(folders[folders.count - equalTail - 1])
        let separator = equalTail == 1 ? " › " : " › … › "
        return (branch + separator + String(last), branch)
    }

    static func hasFileDate(_ value: Int64, now: Date = Date()) -> Bool {
        value > 0 && Double(value) <= now.timeIntervalSince1970 + 86_400
    }

    static func fileDate(_ value: Int64, now: Date = Date()) -> String {
        hasFileDate(value, now: now) ? fileDisplay.string(from: Date(timeIntervalSince1970: Double(value))) : "—"
    }

    nonisolated static func query(_ path: String, _ values: [String: String]) -> String {
        var url = URLComponents()
        url.path = path
        url.queryItems = values.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        // Go treats '+' as a space in a query. A literal plus in a filename must survive.
        url.percentEncodedQuery = url.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return url.string ?? path
    }
}
