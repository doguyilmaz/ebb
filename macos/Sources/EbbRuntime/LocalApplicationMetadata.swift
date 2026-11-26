import EbbCore
import Foundation

/// Keeps the metadata file and its bundle bound while reading local evidence.
struct LocalApplicationMetadata {
    private let file: ArchitecturePath

    init(_ app: ApplicationMetadata) throws {
        guard app.path.lowercased().hasSuffix(".app"), !app.bundleId.isEmpty else { throw ApplicationArchitectureError.unsupported }
        let file = try ArchitecturePath(path: app.path)
        try file.append("Contents", directory: true)
        try file.append("Info.plist", directory: false)
        let size = try file.size()
        guard size > 0, size <= 1_048_576 else { throw ApplicationArchitectureError.unavailable }
        let data = try ArchitecturePath.bytes(file.descriptor, offset: 0, count: Int(size), size: size)
        guard let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              plist["CFBundleIdentifier"] as? String == app.bundleId,
              app.executable == nil || plist["CFBundleExecutable"] as? String == app.executable,
              app.version == nil || (plist["CFBundleShortVersionString"] as? String ?? plist["CFBundleVersion"] as? String) == app.version else {
            throw ApplicationArchitectureError.changed
        }
        try file.validate()
        self.file = file
    }

    func validate() throws { try file.validate() }
}
