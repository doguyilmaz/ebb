import Darwin
import Foundation

struct BackgroundFileIdentity: Equatable, Sendable {
    let device: Int32
    let inode: UInt64
    let size: Int64
    let modified: Int64
    let changed: Int64
    let mode: UInt16
    let owner: UInt32
    let flags: UInt32
    static func read(_ path: String) throws -> BackgroundFileIdentity {
        guard let value = try readIfPresent(path) else { throw BackgroundControlError.unsupported }
        return value
    }
    static func readIfPresent(_ path: String) throws -> BackgroundFileIdentity? {
        var value = stat()
        guard lstat(path, &value) == 0 else {
            if errno == ENOENT { return nil }
            throw BackgroundControlError.unsupported
        }
        return BackgroundFileIdentity(value)
    }
    init(_ value: stat) {
        device = value.st_dev; inode = value.st_ino; size = value.st_size
        modified = Int64(value.st_mtimespec.tv_sec) &* 1_000_000_000 &+ Int64(value.st_mtimespec.tv_nsec)
        changed = Int64(value.st_ctimespec.tv_sec) &* 1_000_000_000 &+ Int64(value.st_ctimespec.tv_nsec)
        mode = value.st_mode; owner = value.st_uid; flags = value.st_flags
    }
}
