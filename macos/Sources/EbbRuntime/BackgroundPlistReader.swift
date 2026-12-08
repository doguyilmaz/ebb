import Foundation

enum BackgroundPlistReader {
    static func read(_ url: URL, limit: Int = 1_048_576) throws -> [String: Any] {
        let file = try BackgroundPlistFile.read(url, limit: limit)
        guard let value = try PropertyListSerialization.propertyList(from: file.data, options: [], format: nil) as? [String: Any] else { throw CocoaError(.fileReadCorruptFile) }
        return value
    }
}
