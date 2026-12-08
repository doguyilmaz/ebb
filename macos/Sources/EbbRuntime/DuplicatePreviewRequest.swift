import Foundation
import EbbCore

public struct DuplicatePreviewRequest: Hashable, Sendable {
    public let path: String
    public let logicalBytes: UInt64
    public let modified: Int64
    public let resultTime: String
    public let stamp: DuplicateFileStamp?
    public let page: Int
    public let resolution: DuplicatePreviewResolution
    public init(path: String, logicalBytes: UInt64, modified: Int64, resultTime: String, stamp: DuplicateFileStamp? = nil, page: Int = 1, resolution: DuplicatePreviewResolution = .thumbnail) {
        self.path = path; self.logicalBytes = logicalBytes; self.modified = modified; self.resultTime = resultTime
        self.stamp = stamp
        self.page = page
        self.resolution = resolution
    }
    public func selectingPage(_ page: Int) -> Self {
        Self(path: path, logicalBytes: logicalBytes, modified: modified, resultTime: resultTime, stamp: stamp, page: page, resolution: resolution)
    }
    public func selectingResolution(_ resolution: DuplicatePreviewResolution) -> Self {
        Self(path: path, logicalBytes: logicalBytes, modified: modified, resultTime: resultTime, stamp: stamp, page: page, resolution: resolution)
    }
    /// Checks the recorded metadata without opening the file. Reads still verify the live identity.
    public var previewRestriction: DuplicatePreviewError? {
        guard supported else { return .unsupported }
        guard logicalBytes > 0 else { return .emptyFile }
        guard logicalBytes <= Self.maximumBytes else { return .tooLarge }
        guard let stamp, stamp.ino != 0, stamp.changed != 0, stamp.links > 0 else { return .unverified }
        guard path.hasPrefix("/"), !path.utf8.contains(0), path.utf8.count <= 4096 else { return .unavailable }
        return nil
    }
    public static let maximumBytes: UInt64 = 32 * 1_048_576

    public var isPDF: Bool { URL(fileURLWithPath: path, isDirectory: false).pathExtension.lowercased() == "pdf" }
    public var supported: Bool { Self.supports(path: path) }
    public static func supports(path: String) -> Bool {
        ["pdf", "png", "jpg", "jpeg", "heic", "heif", "tif", "tiff", "gif", "bmp", "webp", "avif"].contains(URL(fileURLWithPath: path, isDirectory: false).pathExtension.lowercased())
    }
}
