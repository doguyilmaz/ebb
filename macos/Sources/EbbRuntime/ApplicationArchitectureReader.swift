import EbbCore
import Foundation

/// One background actor boundary. Reads the selected main executable only;
/// never launches, signs, rewrites or recursively enumerates an application.
public actor ApplicationArchitectureReader {
    public init() {}

    public func read(_ app: ApplicationMetadata) async throws -> ApplicationArchitectureReport {
        try Task.checkCancellation()
        guard let executable = app.executable, ArchitecturePath.validComponent(executable), app.path.lowercased().hasSuffix(".app") else { throw ApplicationArchitectureError.unsupported }
        let metadata = try ArchitecturePath(path: app.path)
        try metadata.append("Contents", directory: true)
        try metadata.append("Info.plist", directory: false)
        let size = try metadata.size()
        guard size > 0, size <= 1_048_576 else { throw ApplicationArchitectureError.unavailable }
        let data = try ArchitecturePath.bytes(metadata.descriptor, offset: 0, count: Int(size), size: size)
        guard let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              plist["CFBundleIdentifier"] as? String == app.bundleId,
              plist["CFBundleExecutable"] as? String == executable,
              app.version == nil || (plist["CFBundleShortVersionString"] as? String ?? plist["CFBundleVersion"] as? String) == app.version else { throw ApplicationArchitectureError.changed }
        let binary = try ArchitecturePath(path: app.path)
        try binary.append("Contents", directory: true)
        try binary.append("MacOS", directory: true)
        try binary.append(executable, directory: false)
        let length = try binary.size()
        let report = try MachOHeaderReader.read(size: length) { offset, count in
            try ArchitecturePath.bytes(binary.descriptor, offset: offset, count: count, size: length)
        }
        guard report.architectures.allSatisfy({ $0.fileType == 2 }) else { throw ApplicationArchitectureError.unsupported }
        try metadata.validate(); try binary.validate()
        return report
    }
}
