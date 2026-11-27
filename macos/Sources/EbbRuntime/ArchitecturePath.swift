import Darwin
import Foundation

/// Retains the no-follow descriptor chain and rechecks every parent edge.
/// Directory timestamps are deliberately excluded: unrelated sibling changes
/// do not invalidate a read. Leaf files additionally retain their full stamp.
final class ArchitecturePath {
    private var edges: [(parent: Int32, name: String, file: Int32, stamp: BackgroundFileIdentity)] = []
    private let root: Int32
    var descriptor: Int32 { edges.last?.file ?? root }

    init(path: String) throws {
        guard path.hasPrefix("/"), path.utf8.count <= 4096, !path.utf8.contains(0) else { throw ApplicationArchitectureError.unavailable }
        // Foundation can return /var or /tmp even after resolving symlinks.
        // Admit only these OS aliases, with their exact expected targets; no
        // selected bundle, descendant or arbitrary ancestor alias is followed.
        var nativePath = path
        for alias in ["var", "tmp"] where path.hasPrefix("/" + alias + "/") {
            var target = [UInt8](repeating: 0, count: 64)
            let count = readlink("/" + alias, &target, target.count)
            guard count > 0, String(decoding: target.prefix(count), as: UTF8.self) == "private/" + alias else { throw ApplicationArchitectureError.unavailable }
            nativePath = "/private" + path
        }
        let parts = nativePath.split(separator: "/", omittingEmptySubsequences: false).dropFirst().map(String.init)
        guard !parts.isEmpty, parts.count <= 128, parts.allSatisfy(Self.validComponent) else { throw ApplicationArchitectureError.unavailable }
        root = open("/", O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK)
        guard root >= 0 else { throw ApplicationArchitectureError.unavailable }
        for part in parts { try append(part, directory: true) }
    }
    deinit { for edge in edges.reversed() { close(edge.file) }; close(root) }

    static func validComponent(_ part: String) -> Bool {
        !part.isEmpty && part != "." && part != ".." && part.utf8.count <= 255 && !part.contains("/") && !part.utf8.contains(0)
    }
    func append(_ name: String, directory: Bool) throws {
        try Task.checkCancellation()
        guard Self.validComponent(name) else { throw ApplicationArchitectureError.unavailable }
        let parent = descriptor
        var info = stat()
        guard fstatat(parent, name, &info, AT_SYMLINK_NOFOLLOW) == 0,
              info.st_mode & S_IFMT == (directory ? S_IFDIR : S_IFREG), info.st_flags & 0x4000_0000 == 0 else { throw ApplicationArchitectureError.unavailable }
        let flags = O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK | O_NOCTTY | (directory ? O_DIRECTORY : 0)
        let file = openat(parent, name, flags)
        guard file >= 0 else { throw ApplicationArchitectureError.unavailable }
        let stamp = BackgroundFileIdentity(info)
        var opened = stat()
        guard fstat(file, &opened) == 0 else {
            close(file)
            throw ApplicationArchitectureError.unavailable
        }
        guard sameIdentity(BackgroundFileIdentity(opened), stamp) else {
            close(file)
            throw ApplicationArchitectureError.changed
        }
        edges.append((parent, name, file, stamp))
    }
    func validate() throws {
        try Task.checkCancellation()
        for edge in edges {
            var pathInfo = stat(), opened = stat()
            guard fstatat(edge.parent, edge.name, &pathInfo, AT_SYMLINK_NOFOLLOW) == 0 else {
                throw errno == ENOENT ? ApplicationArchitectureError.changed : ApplicationArchitectureError.unavailable
            }
            guard fstat(edge.file, &opened) == 0 else { throw ApplicationArchitectureError.unavailable }
            guard sameIdentity(BackgroundFileIdentity(pathInfo), edge.stamp),
                  sameIdentity(BackgroundFileIdentity(opened), edge.stamp) else { throw ApplicationArchitectureError.changed }
        }
    }
    private func sameIdentity(_ value: BackgroundFileIdentity, _ expected: BackgroundFileIdentity) -> Bool {
        if expected.mode & S_IFMT == S_IFREG { return value == expected }
        return value.device == expected.device && value.inode == expected.inode && value.mode == expected.mode && value.owner == expected.owner && value.flags == expected.flags
    }
    static func bytes(_ descriptor: Int32, offset: UInt64, count: Int, size: UInt64) throws -> Data {
        try Task.checkCancellation()
        guard count >= 0, count <= 1_048_576, offset <= size, UInt64(count) <= size - offset,
              offset <= UInt64(Int64.max), UInt64(count) <= UInt64(Int64.max) - offset else { throw ApplicationArchitectureError.malformed }
        var data = Data(count: count), consumed = 0
        try data.withUnsafeMutableBytes { buffer in
            while consumed < count {
                try Task.checkCancellation()
                let result = pread(descriptor, buffer.baseAddress!.advanced(by: consumed), count - consumed, off_t(offset) + off_t(consumed))
                if result < 0 && errno == EINTR { continue }
                guard result >= 0 else { throw ApplicationArchitectureError.unavailable }
                guard result > 0 else { throw ApplicationArchitectureError.changed }
                consumed += result
            }
        }
        return data
    }
    func size() throws -> UInt64 {
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_size >= 0 else { throw ApplicationArchitectureError.unavailable }
        return UInt64(info.st_size)
    }
}
