public struct ImageCandidateSummary: Codable, Sendable, Equatable {
    public let root: String
    public let time: String
    public let candidates: Int
    public let skipped: Int
    public let encodedBytes: UInt64
    public let observedFiles: UInt64
    public let nonImageFiles: UInt64
    public let incompleteDirectories: UInt64
    public let problems: Int
    public let elapsed: Int64

    public init(root: String, time: String, candidates: Int, skipped: Int, encodedBytes: UInt64, observedFiles: UInt64, nonImageFiles: UInt64, incompleteDirectories: UInt64, problems: Int, elapsed: Int64) {
        self.root = root
        self.time = time
        self.candidates = candidates
        self.skipped = skipped
        self.encodedBytes = encodedBytes
        self.observedFiles = observedFiles
        self.nonImageFiles = nonImageFiles
        self.incompleteDirectories = incompleteDirectories
        self.problems = problems
        self.elapsed = elapsed
    }
}
