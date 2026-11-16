public struct FolderDuplicateInventory: Codable, Sendable, Equatable {
    public let root: String
    public let files: UInt64
    public let directories: UInt64
    public let problems: Int
    public let elapsed: Int64

    public init(root: String, files: UInt64 = 0, directories: UInt64 = 0, problems: Int = 0, elapsed: Int64 = 0) {
        self.root = root; self.files = files; self.directories = directories; self.problems = problems; self.elapsed = elapsed
    }
}
