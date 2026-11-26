import EbbCore
import Foundation

/// One background actor boundary. Reads the selected main executable only;
/// never launches, signs, rewrites or recursively enumerates an application.
public actor ApplicationArchitectureReader {
    public init() {}

    public func read(_ app: ApplicationMetadata) async throws -> ApplicationArchitectureReport {
        try Task.checkCancellation()
        guard let executable = app.executable, ArchitecturePath.validComponent(executable) else { throw ApplicationArchitectureError.unsupported }
        let metadata = try LocalApplicationMetadata(app)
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
