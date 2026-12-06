public struct ScanOnlineOnly: Codable, Sendable, Equatable {
    public let files: UInt64
    public let folders: UInt64

    public init(files: UInt64, folders: UInt64) {
        self.files = files
        self.folders = folders
    }
}
