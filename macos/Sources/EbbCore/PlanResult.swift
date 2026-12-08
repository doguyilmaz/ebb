import Foundation

public struct PlanResult: Codable, Sendable, Equatable {
    public let planId: String
    public let freed: UInt64
    public let done: Int
    public let refused: Int
    public let failed: Int
    public let manual: Int
    public let unprocessed: Int
    public let ops: [Operation]
    public let space: SpaceChange?

    public struct SpaceChange: Codable, Sendable, Equatable {
        public let freeBefore: UInt64
        public let freeAfter: UInt64
        public let gained: Int64

        public init(freeBefore: UInt64, freeAfter: UInt64, gained: Int64) {
            self.freeBefore = freeBefore; self.freeAfter = freeAfter; self.gained = gained
        }
    }

    public init(planId: String, freed: UInt64 = 0, done: Int = 0, refused: Int = 0, failed: Int = 0, manual: Int = 0, unprocessed: Int = 0, ops: [Operation] = [], space: SpaceChange? = nil) {
        self.planId = planId
        self.freed = freed
        self.done = done
        self.refused = refused
        self.failed = failed
        self.manual = manual
        self.unprocessed = unprocessed
        self.ops = ops
        self.space = space
    }

    private enum CodingKeys: String, CodingKey { case planId, freed, done, refused, failed, manual, unprocessed, ops, space }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        planId = try c.decode(String.self, forKey: .planId)
        freed = try c.decode(UInt64.self, forKey: .freed)
        done = try c.decode(Int.self, forKey: .done)
        refused = try c.decode(Int.self, forKey: .refused)
        failed = try c.decode(Int.self, forKey: .failed)
        manual = try c.decode(Int.self, forKey: .manual)
        unprocessed = try c.decodeIfPresent(Int.self, forKey: .unprocessed) ?? 0
        ops = try decodeArray(Operation.self, from: c, forKey: .ops)
        space = try c.decodeIfPresent(SpaceChange.self, forKey: .space)
    }
}
