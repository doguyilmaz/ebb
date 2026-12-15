import Darwin
import Foundation

/// A snapshot of local model references. Layer lengths are logical file sizes,
/// never an estimate of space a filesystem or model manager will release.
public struct LocalModelInventory: Sendable {
    public struct Model: Sendable, Identifiable {
        public let id: String
        public let bytes: UInt64
        fileprivate let layers: Set<String>
    }

    public struct Usage: Sendable, Equatable {
        public let exclusive: UInt64
        public let shared: UInt64
    }

    public let models: [Model]
    private let layers: [String: (bytes: UInt64, owners: Int)]

    public func usage(for selection: Set<String>) -> Usage {
        var counts: [String: Int] = [:]
        for model in models where selection.contains(model.id) {
            for key in model.layers { counts[key, default: 0] += 1 }
        }
        var exclusive: UInt64 = 0, shared: UInt64 = 0
        for (key, count) in counts {
            guard let layer = layers[key] else { continue }
            if count == layer.owners { exclusive += layer.bytes } else { shared += layer.bytes }
        }
        return Usage(exclusive: exclusive, shared: shared)
    }

    public static var location: String {
        ModelStore.ollama.location
    }

    public static func read() throws -> Self { try ModelStore.ollama.read() }

    init(records: [String: Set<String>], layers: [String: (bytes: UInt64, owners: Int)]) {
        self.layers = layers
        models = records.map { id, files in
            Model(id: id, bytes: files.reduce(0) { $0 + (layers[$1]?.bytes ?? 0) }, layers: files)
        }.sorted { $0.bytes == $1.bytes ? $0.id < $1.id : $0.bytes > $1.bytes }
    }

    private struct Manifest: Decodable {
        struct Layer: Decodable {
            let digest: String
            let size: UInt64
        }
        let schemaVersion: Int
        let config: Layer
        let layers: [Layer]
    }

    private enum Failure: Error { case incomplete }

    static func read(at root: String) throws -> Self {
        let blobs = try ArchitecturePath(path: root + "/blobs")
        var models: [String: Set<String>] = [:]
        var layers: [String: (bytes: UInt64, owners: Int)] = [:]
        var entries = 0, remaining = 8 * 1024 * 1024
        var total: UInt64 = 0
        func inspect(_ path: String, _ names: [String]) throws {
            try Task.checkCancellation()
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
                    $0.withMemoryRebound(to: CChar.self, capacity: Int(entry.pointee.d_namlen) + 1) {
                        String(validatingCString: $0)
                    }
                }
                guard let name else { throw Failure.incomplete }
                if name == "." || name == ".." { continue }
                entries += 1
                guard entries <= 4096, name.utf8.allSatisfy({ (33...126).contains($0) }) else { throw Failure.incomplete }
                if names.count < 3 {
                    try inspect(path + "/" + name, names + [name])
                    continue
                }
                let file = try ArchitecturePath(path: path)
                try file.append(name, directory: false)
                let size = try file.size()
                guard size > 0, size <= 131072, size <= remaining, models.count < 1024 else { throw Failure.incomplete }
                remaining -= Int(size)
                let data = try ArchitecturePath.bytes(file.descriptor, offset: 0, count: Int(size), size: size)
                try file.validate()
                let manifest = try JSONDecoder().decode(Manifest.self, from: data)
                guard manifest.schemaVersion == 2, !manifest.layers.isEmpty else { throw Failure.incomplete }
                var keys = Set<String>()
                for layer in manifest.layers + [manifest.config] {
                    let digest = layer.digest
                    guard digest.hasPrefix("sha256:"), digest.utf8.count == 71,
                          digest.utf8.dropFirst(7).allSatisfy({ (48...57).contains($0) || (97...102).contains($0) })
                    else { throw Failure.incomplete }
                    if let known = layers[digest] {
                        guard known.bytes == layer.size else { throw Failure.incomplete }
                    } else {
                        let filename = "sha256-" + digest.dropFirst(7)
                        var info = stat()
                        guard fstatat(blobs.descriptor, filename, &info, AT_SYMLINK_NOFOLLOW) == 0,
                              info.st_mode & S_IFMT == S_IFREG, info.st_flags & UInt32(SF_DATALESS) == 0,
                              info.st_size >= 0, UInt64(info.st_size) == layer.size, total <= UInt64.max - layer.size
                        else { throw Failure.incomplete }
                        total += layer.size
                        layers[digest] = (layer.size, 0)
                    }
                    if keys.insert(digest).inserted {
                        layers[digest]?.owners += 1
                    }
                }
                let id = names.joined(separator: "/") + ":" + name
                guard models.updateValue(keys, forKey: id) == nil else { throw Failure.incomplete }
            }
            try directory.validate()
            guard fstat(fd, &after) == 0, BackgroundFileIdentity(before) == BackgroundFileIdentity(after) else { throw Failure.incomplete }
        }
        try inspect(root + "/manifests", [])
        try blobs.validate()
        return Self(records: models, layers: layers)
    }
}
