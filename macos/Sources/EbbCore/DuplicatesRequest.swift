import Foundation

public struct DuplicatesRequest: Codable, Sendable, Equatable {
    public let path: String?
    public let minSize: UInt64?
    public let referencePath: String?

    public init(path: String? = nil, minSize: UInt64? = nil, referencePath: String? = nil) {
        self.path = path
        self.minSize = minSize
        self.referencePath = referencePath
    }
}
