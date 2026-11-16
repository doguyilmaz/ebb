import Foundation
import EbbCore

public struct DuplicatePreviewRequest: Hashable, Sendable {
    public let path: String
    public let logicalBytes: UInt64
    public let modified: Int64
    public let resultTime: String
    public let stamp: DuplicateFileStamp?
    public init(path: String, logicalBytes: UInt64, modified: Int64, resultTime: String, stamp: DuplicateFileStamp? = nil) {
        self.path = path; self.logicalBytes = logicalBytes; self.modified = modified; self.resultTime = resultTime
        self.stamp = stamp
    }
    public var supported: Bool {
        ["pdf", "png", "jpg", "jpeg", "heic", "heif", "tif", "tiff", "gif", "bmp", "webp", "avif"].contains(URL(fileURLWithPath: path).pathExtension.lowercased())
    }
}
