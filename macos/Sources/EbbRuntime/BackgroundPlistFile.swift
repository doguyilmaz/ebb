import Darwin
import Foundation

struct BackgroundPlistFile: Equatable, Sendable {
    let path: String
    let resolved: String
    let alias: BackgroundFileIdentity
    let target: BackgroundFileIdentity
    let data: Data

    static func read(_ url: URL, limit: Int = 1_048_576) throws -> BackgroundPlistFile {
        let path = url.path, alias = try BackgroundFileIdentity.read(url.path)
        let resolved = url.resolvingSymlinksInPath().path
        let before = try BackgroundFileIdentity.read(resolved)
        guard before.mode & S_IFMT == S_IFREG, before.flags & 0x40000000 == 0, before.size >= 0, before.size <= limit else { throw BackgroundControlError.unsupported }
        let descriptor = open(resolved, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC | O_NOCTTY)
        guard descriptor >= 0 else { throw BackgroundControlError.unsupported }
        defer { close(descriptor) }
        var info = stat()
        guard fstat(descriptor, &info) == 0, BackgroundFileIdentity(info) == before else { throw BackgroundControlError.configurationChanged }
        let data = try readBytes(descriptor, limit: limit)
        guard fstat(descriptor, &info) == 0, BackgroundFileIdentity(info) == before,
              data.count == before.size, try BackgroundFileIdentity.read(path) == alias,
              try BackgroundFileIdentity.read(resolved) == before,
              url.resolvingSymlinksInPath().path.utf8.elementsEqual(resolved.utf8) else { throw BackgroundControlError.configurationChanged }
        return BackgroundPlistFile(path: path, resolved: resolved, alias: alias, target: before, data: data)
    }

    static func controlBytes(in directory: Int32, named name: String, limit: Int) throws -> Data? {
        var info = stat()
        guard fstatat(directory, name, &info, AT_SYMLINK_NOFOLLOW) == 0 else { throw BackgroundControlError.configurationChanged }
        let before = BackgroundFileIdentity(info)
        if before.mode & S_IFMT == S_IFDIR { return nil }
        guard before.mode & S_IFMT == S_IFREG, before.flags & 0x40000000 == 0, before.size >= 0, before.size <= limit else {
            throw BackgroundControlError.labelCheckIncomplete
        }
        let descriptor = openat(directory, name, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC | O_NOCTTY)
        guard descriptor >= 0 else { throw BackgroundControlError.configurationChanged }
        defer { close(descriptor) }
        guard fstat(descriptor, &info) == 0, BackgroundFileIdentity(info) == before else { throw BackgroundControlError.configurationChanged }
        let data = try readBytes(descriptor, limit: limit)
        guard fstat(descriptor, &info) == 0, BackgroundFileIdentity(info) == before, data.count == before.size,
              fstatat(directory, name, &info, AT_SYMLINK_NOFOLLOW) == 0, BackgroundFileIdentity(info) == before else {
            throw BackgroundControlError.configurationChanged
        }
        return data
    }

    private static func readBytes(_ descriptor: Int32, limit: Int) throws -> Data {
        var data = Data(), buffer = [UInt8](repeating: 0, count: 16_384)
        while true {
            try Task.checkCancellation()
            let amount = Darwin.read(descriptor, &buffer, min(buffer.count, limit + 1 - data.count))
            if amount == 0 { break }
            if amount < 0 { if errno == EINTR { continue }; throw BackgroundControlError.unsupported }
            data.append(contentsOf: buffer.prefix(amount))
            guard data.count <= limit else { throw BackgroundControlError.unsupported }
        }
        return data
    }
}
