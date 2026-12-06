import Foundation

/// Opaque UI observation tags are bounded independently of legacy metadata.
enum ApplicationRevisionDecoder {
    static func decode<Key: CodingKey>(from container: KeyedDecodingContainer<Key>, key: Key) throws -> String? {
        let revision = try container.decodeIfPresent(String.self, forKey: key).flatMap { $0.isEmpty ? nil : $0 }
        guard revision.map({ $0.utf8.count <= 128 && $0.utf8.allSatisfy({ (33...126).contains($0) }) }) ?? true else {
            throw DecodingError.dataCorruptedError(forKey: key, in: container, debugDescription: "Application observation revision exceeds its bounds")
        }
        return revision
    }
}
