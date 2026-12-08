import CryptoKit
import Darwin
import Foundation

enum BrewApplicationReader {
    static func read(_ paths: [String]) throws -> [BrewApplication] {
        try paths.map { path in
            try Task.checkCancellation()
            let resolved = URL(fileURLWithPath: path).resolvingSymlinksInPath().path
            var info = stat()
            if stat(resolved, &info) < 0 {
                guard errno == ENOENT else { throw BrewError.applicationUnreadable(path) }
                return BrewApplication(path: path, resolvedPath: resolved, bundleID: nil, version: nil, build: nil, present: false, device: nil, inode: nil, infoDigest: nil)
            }
            guard (info.st_mode & S_IFMT) == S_IFDIR else { throw BrewError.applicationUnreadable(path) }
            let plist = resolved + "/Contents/Info.plist"
            let descriptor = open(plist, O_RDONLY | O_NONBLOCK | O_CLOEXEC)
            if descriptor < 0 { throw BrewError.applicationUnreadable(path) }
            defer { close(descriptor) }
            var before = stat()
            guard fstat(descriptor, &before) == 0, (before.st_mode & S_IFMT) == S_IFREG, before.st_size > 0, before.st_size <= 1_048_576 else { throw BrewError.applicationUnreadable(path) }
            var data = Data(), chunk = [UInt8](repeating: 0, count: 4096)
            while true {
                let amount = Darwin.read(descriptor, &chunk, min(chunk.count, 1_048_577 - data.count))
                if amount == 0 { break }
                if amount < 0 { if errno == EINTR { continue }; throw BrewError.applicationUnreadable(path) }
                data.append(contentsOf: chunk.prefix(amount))
                guard data.count <= 1_048_576 else { throw BrewError.applicationUnreadable(path) }
            }
            var after = stat()
            guard fstat(descriptor, &after) == 0, before.st_size == after.st_size, before.st_mtimespec.tv_sec == after.st_mtimespec.tv_sec, before.st_mtimespec.tv_nsec == after.st_mtimespec.tv_nsec,
                  let fields = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { throw BrewError.applicationUnreadable(path) }
            return BrewApplication(path: path, resolvedPath: resolved, bundleID: fields["CFBundleIdentifier"] as? String, version: fields["CFBundleShortVersionString"] as? String, build: fields["CFBundleVersion"] as? String, present: true, device: info.st_dev, inode: info.st_ino, infoDigest: SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined())
        }
    }
}
