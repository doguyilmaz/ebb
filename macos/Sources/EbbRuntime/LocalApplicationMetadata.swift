import EbbCore
import Foundation

/// Keeps the metadata file and its bundle bound while reading local evidence.
struct LocalApplicationMetadata {
    private let file: ArchitecturePath
    let application: ApplicationMetadata

    init(_ app: ApplicationMetadata) throws {
        guard !app.bundleId.isEmpty else { throw ApplicationArchitectureError.unsupported }
        try self.init(path: app.path)
        guard application.bundleId == app.bundleId,
              app.executable == nil || application.executable == app.executable,
              app.version == nil || application.version == app.version else { throw ApplicationArchitectureError.changed }
    }

    init(path: String) throws {
        guard path.lowercased().hasSuffix(".app") else { throw ApplicationArchitectureError.unsupported }
        let file = try ArchitecturePath(path: path)
        try file.append("Contents", directory: true)
        try file.append("Info.plist", directory: false)
        let size = try file.size()
        guard size > 0, size <= 1_048_576 else { throw ApplicationArchitectureError.unavailable }
        let data = try ArchitecturePath.bytes(file.descriptor, offset: 0, count: Int(size), size: size)
        guard let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let identifier = plist["CFBundleIdentifier"] as? String, !identifier.isEmpty else {
            throw ApplicationArchitectureError.changed
        }
        try file.validate()
        let folderName = URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
        application = ApplicationMetadata(name: plist["CFBundleDisplayName"] as? String ?? plist["CFBundleName"] as? String ?? folderName,
            bundleId: identifier, version: plist["CFBundleShortVersionString"] as? String ?? plist["CFBundleVersion"] as? String,
            path: path, executable: plist["CFBundleExecutable"] as? String)
        self.file = file
    }

    func validate() throws { try file.validate() }
}
