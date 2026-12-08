import Foundation

public struct DirectoryResponse: Codable, Sendable, Equatable {
    public let path: String
    public let items: [FileItem]
    public let total: Int
    public let matched: Int
    public let truncated: Bool
    public let unreadable: Int
    public let changed: Int

    private enum CodingKeys: String, CodingKey { case path, items, total, matched, truncated, unreadable, changed }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        path = try c.decode(String.self, forKey: .path)
        items = try decodeArray(FileItem.self, from: c, forKey: .items)
        total = try c.decode(Int.self, forKey: .total)
        matched = try c.decode(Int.self, forKey: .matched)
        truncated = try c.decode(Bool.self, forKey: .truncated)
        unreadable = try c.decode(Int.self, forKey: .unreadable)
        changed = try c.decode(Int.self, forKey: .changed)
    }
}
