import Foundation

public struct DuplicateResult: Codable, Sendable, Equatable {
    public let root: String
    public let referencePath: String?
    public let time: String
    public let minSize: UInt64?
    public let verification: String?
    public let groups: [DuplicateGroup]
    public let wasted: UInt64
    public let hashed: Int
    public let elapsed: Int64
    public let skipped: Int

    public init(root: String, time: String, groups: [DuplicateGroup] = [], wasted: UInt64 = 0, hashed: Int = 0, elapsed: Int64 = 0, minSize: UInt64? = nil, verification: String? = nil, referencePath: String? = nil, skipped: Int = 0) {
        self.root = root
        self.referencePath = referencePath
        self.time = time
        self.minSize = minSize
        self.verification = verification
        self.groups = groups
        self.wasted = wasted
        self.hashed = hashed
        self.elapsed = elapsed
        self.skipped = skipped
    }

    private enum CodingKeys: String, CodingKey { case root, time, minSize, verification, groups, wasted, hashed, elapsed, referencePath, skipped }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        root = try c.decode(String.self, forKey: .root)
        referencePath = try c.decodeIfPresent(String.self, forKey: .referencePath)
        time = try c.decode(String.self, forKey: .time)
        minSize = try c.decodeIfPresent(UInt64.self, forKey: .minSize)
        verification = try c.decodeIfPresent(String.self, forKey: .verification)
        groups = try decodeArray(DuplicateGroup.self, from: c, forKey: .groups)
        wasted = try c.decode(UInt64.self, forKey: .wasted)
        hashed = try c.decode(Int.self, forKey: .hashed)
        elapsed = try c.decode(Int64.self, forKey: .elapsed)
        skipped = try c.decodeIfPresent(Int.self, forKey: .skipped) ?? 0
    }
}
