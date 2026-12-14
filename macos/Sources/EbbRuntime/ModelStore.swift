import Darwin
import Foundation

public enum ModelStore: String, Sendable, Identifiable, CaseIterable {
    case ollama, studio, legacyStudio, hub
    public var id: Self { self }
    public var name: String {
        switch self {
        case .ollama: "Ollama"
        case .studio: "LM Studio"
        case .legacyStudio: "LM Studio (legacy)"
        case .hub: "Hugging Face"
        }
    }
    public var location: String {
        let relative = switch self {
        case .ollama: ".ollama/models"
        case .studio: ".lmstudio/models"
        case .legacyStudio: ".cache/lm-studio/models"
        case .hub: ".cache/huggingface"
        }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(relative, isDirectory: true).path
    }

    public func read() throws -> LocalModelInventory {
        try CloudFileReadPolicy.keepingFilesLocal {
            if self == .ollama { return try LocalModelInventory.read(at: location) }
            return try ModelFileIndex.read(at: location, hub: self == .hub)
        }
    }
}

enum ModelFileIndex {
    private enum Failure: Error { case incomplete }

    static func read(at root: String, hub: Bool) throws -> LocalModelInventory {
        var models: [String: Set<String>] = [:]
        var layers: [String: (bytes: UInt64, owners: Int)] = [:]
        var remaining = 32768
        var total: UInt64 = 0
        let base = hub ? root + "/hub" : root

        func walk(_ path: String, components: [String]) throws {
            try Task.checkCancellation()
            guard components.count <= 16 else { throw Failure.incomplete }
            let directory = try ArchitecturePath(path: path)
            let fd = fcntl(directory.descriptor, F_DUPFD_CLOEXEC, 0)
            guard fd >= 0 else { throw Failure.incomplete }
            guard let stream = fdopendir(fd) else { close(fd); throw Failure.incomplete }
            defer { closedir(stream) }
            var before = stat(), after = stat()
            guard fstat(fd, &before) == 0 else { throw Failure.incomplete }
            while true {
                try Task.checkCancellation()
                errno = 0
                guard let entry = readdir(stream) else {
                    if errno != 0 { throw Failure.incomplete }
                    break
                }
                let name = withUnsafePointer(to: &entry.pointee.d_name) {
                    $0.withMemoryRebound(to: CChar.self, capacity: Int(entry.pointee.d_namlen) + 1) { String(validatingCString: $0) }
                }
                guard let name else { throw Failure.incomplete }
                if name == "." || name == ".." { continue }
                remaining -= 1
                guard remaining >= 0, ArchitecturePath.validComponent(name) else { throw Failure.incomplete }
                if name.hasPrefix(".") { continue }
                if hub && components.isEmpty && !name.hasPrefix("models--") { continue }
                if hub && components.count == 1 && name != "snapshots" { continue }
                var info = stat()
                guard fstatat(fd, name, &info, AT_SYMLINK_NOFOLLOW) == 0,
                      info.st_flags & UInt32(SF_DATALESS) == 0 else { throw Failure.incomplete }
                if info.st_mode & S_IFMT == S_IFDIR {
                    try walk(path + "/" + name, components: components + [name])
                    continue
                }
                let depth = hub ? 3 : 2
                guard components.count >= depth else { throw Failure.incomplete }
                if hub && info.st_mode & S_IFMT == S_IFLNK {
                    // Decode only the canonical relative blob reference. Never follow the link.
                    var buffer = [UInt8](repeating: 0, count: 512)
                    let count = readlinkat(fd, name, &buffer, buffer.count)
                    let prefix = String(repeating: "../", count: components.count - 1) + "blobs/"
                    guard count > 0, count < buffer.count, let target = String(bytes: buffer.prefix(count), encoding: .utf8),
                          target.hasPrefix(prefix) else { throw Failure.incomplete }
                    let hash = String(target.dropFirst(prefix.count))
                    guard [40, 64].contains(hash.utf8.count), hash.allSatisfy(\.isHexDigit), hash.utf8.count == hash.count else {
                        throw Failure.incomplete
                    }
                    let blobs = try ArchitecturePath(path: base + "/" + components[0] + "/blobs")
                    guard fstatat(blobs.descriptor, hash, &info, AT_SYMLINK_NOFOLLOW) == 0 else { throw Failure.incomplete }
                    try blobs.validate()
                }
                guard info.st_mode & S_IFMT == S_IFREG, info.st_size >= 0,
                      info.st_flags & UInt32(SF_DATALESS) == 0 else { throw Failure.incomplete }
                let model: String
                if hub {
                    let repository = components[0].dropFirst("models--".count)
                    guard !repository.isEmpty, !repository.contains(" @ ") else { throw Failure.incomplete }
                    model = repository.replacingOccurrences(of: "--", with: "/") + " @ " + components[2]
                } else {
                    model = components.prefix(depth).joined(separator: "/")
                }
                let key = "\(info.st_dev):\(info.st_ino)"
                let bytes = UInt64(info.st_size)
                if let layer = layers[key] {
                    guard bytes == layer.bytes else { throw Failure.incomplete }
                } else {
                    guard total <= .max - bytes else { throw Failure.incomplete }
                    total += bytes
                    layers[key] = (bytes, 0)
                }
                if models[model, default: []].insert(key).inserted { layers[key]?.owners += 1 }
                guard models.count <= 2048 else { throw Failure.incomplete }
            }
            try directory.validate()
            guard fstat(fd, &after) == 0, BackgroundFileIdentity(before) == BackgroundFileIdentity(after) else { throw Failure.incomplete }
        }
        try walk(base, components: [])
        return LocalModelInventory(records: models, layers: layers)
    }
}
