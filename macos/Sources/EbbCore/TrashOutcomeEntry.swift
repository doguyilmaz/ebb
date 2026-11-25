public struct TrashOutcomeEntry: Codable, Sendable, Equatable {
    public let name: String
    public let folder: Bool
    public let state: String
    public let reason: String?
    public let removedWithin: Int?

    public init(name: String, folder: Bool = false, state: String, reason: String? = nil, removedWithin: Int? = nil) {
        self.name = name
        self.folder = folder
        self.state = state
        self.reason = reason
        self.removedWithin = removedWithin
    }
}
