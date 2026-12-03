import Foundation

public struct DuplicateGroup: Codable, Sendable, Equatable, Identifiable {
    public let size: UInt64
    public let copies: [DuplicateCopy]
    public let wasted: UInt64
    public let contentHash: String?

    public var id: String { copies.first?.path ?? String(size) }

    /// The native review draft keys choices by user-visible String equality.
    public var hasIndistinguishablePaths: Bool {
        if copies.count == 2 { return copies[0].path == copies[1].path }
        var seen = Set<String>()
        return copies.contains { !seen.insert($0.path).inserted }
    }

    public init(size: UInt64, copies: [DuplicateCopy] = [], wasted: UInt64 = 0, contentHash: String? = nil) {
        self.size = size
        self.copies = copies
        self.wasted = wasted
        self.contentHash = contentHash
    }

    private enum CodingKeys: String, CodingKey { case size, copies, wasted, contentHash = "hash" }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        size = try c.decode(UInt64.self, forKey: .size)
        copies = try decodeArray(DuplicateCopy.self, from: c, forKey: .copies)
        wasted = try c.decode(UInt64.self, forKey: .wasted)
        contentHash = try c.decodeIfPresent(String.self, forKey: .contentHash)
    }
}
