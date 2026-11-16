import Foundation

public struct DuplicateCopy: Codable, Sendable, Equatable, Identifiable {
    public let path: String
    public let mtime: Int64
    public let bytes: UInt64
    public let stamp: DuplicateFileStamp?

    public var id: String { path }

    public init(path: String, mtime: Int64 = 0, bytes: UInt64 = 0, stamp: DuplicateFileStamp? = nil) {
        self.path = path
        self.mtime = mtime
        self.bytes = bytes
        self.stamp = stamp
    }
}
