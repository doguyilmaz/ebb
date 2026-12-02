public struct TrashOutcome: Codable, Sendable, Equatable {
    public let sizeUnestimated: Bool?
    public let removed: Int
    public let kept: Int
    public let incomplete: Int
    public let unprocessed: Int
    public let removedWithin: Int?
    public let entries: [TrashOutcomeEntry]

    public var didRemoveItems: Bool {
        removed > 0 || (removedWithin ?? 0) > 0
    }

    public init(removed: Int = 0, kept: Int = 0, incomplete: Int = 0, unprocessed: Int = 0, removedWithin: Int? = nil, entries: [TrashOutcomeEntry], sizeUnestimated: Bool? = nil) {
        self.sizeUnestimated = sizeUnestimated
        self.removed = removed
        self.kept = kept
        self.incomplete = incomplete
        self.unprocessed = unprocessed
        self.removedWithin = removedWithin
        self.entries = entries
    }
}
