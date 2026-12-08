import Foundation

/// Engine-recorded identity of the file whose content was compared.
/// This is display/read validation metadata, never client deletion authority.
public struct DuplicateFileStamp: Codable, Hashable, Sendable {
    public let dev: Int64
    public let ino: UInt64
    public let size: Int64
    public let modified: Int64
    public let changed: Int64
    public let mode: UInt32
    public let links: UInt64
    public init(dev: Int64, ino: UInt64, size: Int64, modified: Int64, changed: Int64, mode: UInt32, links: UInt64) {
        self.dev = dev; self.ino = ino; self.size = size; self.modified = modified; self.changed = changed; self.mode = mode; self.links = links
    }
}
