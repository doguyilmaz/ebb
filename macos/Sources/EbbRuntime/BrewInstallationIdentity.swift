import Darwin
import Foundation

struct BrewInstallationIdentity: Equatable, Sendable {
    let path: String
    let device: Int32
    let inode: UInt64
    let size: Int64
    let seconds: Int64
    let nanoseconds: Int64
    static func read(_ executable: String) throws -> BrewInstallationIdentity {
        let path = URL(fileURLWithPath: executable).resolvingSymlinksInPath().path
        var info = stat()
        guard stat(path, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG, access(path, X_OK) == 0 else { throw BrewError.unavailable }
        return BrewInstallationIdentity(path: path, device: info.st_dev, inode: info.st_ino, size: info.st_size, seconds: Int64(info.st_mtimespec.tv_sec), nanoseconds: Int64(info.st_mtimespec.tv_nsec))
    }
}
