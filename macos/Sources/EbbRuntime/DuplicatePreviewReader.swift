import Darwin
import Foundation

enum DuplicatePreviewReader {
    static let maximumBytes: UInt64 = 32 * 1_048_576

    static func read(_ request: DuplicatePreviewRequest) throws -> Data {
        try withVerifiedFile(request) { path in
            var data = Data()
            data.reserveCapacity(Int(request.logicalBytes))
            while data.count < Int(request.logicalBytes) {
                try Task.checkCancellation()
                let count = min(1_048_576, Int(request.logicalBytes) - data.count)
                data.append(try ArchitecturePath.bytes(path.descriptor, offset: UInt64(data.count), count: count, size: request.logicalBytes))
            }
            return data
        }
    }

    static func revalidate(_ request: DuplicatePreviewRequest) throws {
        try withVerifiedFile(request) { _ in () }
    }

    private static func withVerifiedFile<T>(_ request: DuplicatePreviewRequest, work: (ArchitecturePath) throws -> T) throws -> T {
        guard request.supported else { throw DuplicatePreviewError.unsupported }
        guard request.logicalBytes > 0, request.logicalBytes <= maximumBytes else { throw DuplicatePreviewError.tooLarge }
        guard let stamp = request.stamp, stamp.ino != 0, stamp.changed != 0, stamp.links > 0 else { throw DuplicatePreviewError.unverified }
        guard request.path.hasPrefix("/"), !request.path.utf8.contains(0), request.path.utf8.count <= 4096 else { throw DuplicatePreviewError.unavailable }
        let url = URL(fileURLWithPath: request.path)
        do {
            return try CloudFileReadPolicy.keepingFilesLocal {
                let path = try ArchitecturePath(path: url.deletingLastPathComponent().path)
                try path.append(url.lastPathComponent, directory: false)
                var info = stat()
                guard fstat(path.descriptor, &info) == 0, info.st_flags & 0x4000_0000 == 0 else { throw DuplicatePreviewError.unavailable }
                guard info.st_size >= 0, UInt64(info.st_size) == request.logicalBytes,
                      Int64(info.st_mtimespec.tv_sec) == request.modified,
                      DuplicatePreviewStamp.matches(stamp, info) else { throw DuplicatePreviewError.changed }
                let result = try work(path)
                try path.validate()
                return result
            }
        } catch let error as DuplicatePreviewError { throw error }
        catch is CancellationError { throw CancellationError() }
        catch ApplicationArchitectureError.changed { throw DuplicatePreviewError.changed }
        catch { throw DuplicatePreviewError.unavailable }
    }
}
