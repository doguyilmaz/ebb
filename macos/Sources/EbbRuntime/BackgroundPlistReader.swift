import Darwin
import Foundation

enum BackgroundPlistReader {
    static func read(_ url: URL, limit: Int = 1_048_576) throws -> [String: Any] {
        // Homebrew links its agent plists. Resolve that link, then refuse a
        // replaced leaf or special file; never execute anything from the plist.
        let resolved = url.resolvingSymlinksInPath()
        var before = stat()
        guard lstat(resolved.path, &before) == 0, before.st_mode & S_IFMT == S_IFREG else { throw CocoaError(.fileReadUnknown) }
        let descriptor = open(resolved.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC | O_NOCTTY)
        guard descriptor >= 0 else { throw CocoaError(.fileReadUnknown) }
        defer { close(descriptor) }
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
              info.st_dev == before.st_dev, info.st_ino == before.st_ino else { throw CocoaError(.fileReadUnknown) }
        guard info.st_size >= 0, info.st_size <= limit else { throw CocoaError(.fileReadTooLarge) }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 65_536)
        while true {
            try Task.checkCancellation()
            let count = Darwin.read(descriptor, &buffer, min(buffer.count, limit + 1 - data.count))
            if count == 0 { break }
            if count < 0 {
                if errno == EINTR { continue }
                throw CocoaError(.fileReadUnknown)
            }
            data.append(contentsOf: buffer.prefix(count))
            guard data.count <= limit else { throw CocoaError(.fileReadTooLarge) }
        }
        guard let value = try PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return value
    }
}
