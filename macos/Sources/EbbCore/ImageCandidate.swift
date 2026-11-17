public struct ImageCandidate: Codable, Sendable, Equatable {
    public let path: String
    public let logicalBytes: UInt64
    public let modified: Int64
    public let stamp: DuplicateFileStamp

    public init(path: String, logicalBytes: UInt64, modified: Int64, stamp: DuplicateFileStamp) {
        self.path = path
        self.logicalBytes = logicalBytes
        self.modified = modified
        self.stamp = stamp
    }
}
