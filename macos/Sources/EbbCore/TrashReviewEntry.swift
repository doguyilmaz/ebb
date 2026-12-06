public struct TrashReviewEntry: Codable, Sendable, Equatable {
    public let name: String
    public let folder: Bool
    public let keptReason: String?

    public init(name: String, folder: Bool = false, keptReason: String? = nil) {
        self.name = name
        self.folder = folder
        self.keptReason = keptReason
    }
}
