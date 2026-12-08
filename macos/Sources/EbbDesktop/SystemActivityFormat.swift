import Foundation

@MainActor
enum SystemActivityFormat {
    private static let memoryDisplay: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .memory
        formatter.allowsNonnumericFormatting = false
        return formatter
    }()

    static func memory(_ bytes: UInt64) -> String {
        memoryDisplay.string(fromByteCount: Int64(clamping: bytes))
    }

    static func percent(_ fraction: Double?) -> String {
        guard let fraction, fraction.isFinite else { return "—" }
        return (fraction * 100).formatted(.number.precision(.fractionLength(1))) + "%"
    }

    static func rate(_ value: Double?) -> String {
        guard let value, value.isFinite, value >= 0 else { return "—" }
        let count = Int64(min(Double(Int64.max / 2), value).rounded())
        return ByteCountFormatter.string(fromByteCount: count, countStyle: .decimal) + "/s"
    }
}
