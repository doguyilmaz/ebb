import Foundation

public struct FolderDuplicatesRequest: Codable, Sendable, Equatable {
    public let id: String
    public let path: String
    public let minSize: UInt64?
    public let referencePath: String?
    public let referenceStamp: DuplicateFileStamp?

    public init(id: String = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased(), path: String, minSize: UInt64? = nil, referencePath: String? = nil, referenceStamp: DuplicateFileStamp? = nil) {
        self.id = id; self.path = path; self.minSize = minSize; self.referencePath = referencePath
        self.referenceStamp = referenceStamp
    }
}
