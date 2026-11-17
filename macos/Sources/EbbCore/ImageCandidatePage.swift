public struct ImageCandidatePage: Codable, Sendable, Equatable {
    public let offset: Int
    public let limit: Int
    public let summary: ImageCandidateSummary
    public let candidates: [ImageCandidate]
    public let skipped: [ImageCandidateSkip]

    public init(offset: Int, limit: Int, summary: ImageCandidateSummary, candidates: [ImageCandidate], skipped: [ImageCandidateSkip]) {
        self.offset = offset
        self.limit = limit
        self.summary = summary
        self.candidates = candidates
        self.skipped = skipped
    }
}
