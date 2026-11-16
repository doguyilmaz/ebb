import Foundation

public struct ScanRequest: Codable, Sendable, Equatable {
    public let root: String?
    public let expectedRootIdentity: String?
    public let threads: Int?
    public let gentle: Bool
    public let full: Bool

    public init(root: String? = nil, threads: Int? = nil, gentle: Bool = false, full: Bool = false, expectedRootIdentity: String? = nil) {
        self.root = root
        self.expectedRootIdentity = expectedRootIdentity
        self.threads = threads
        self.gentle = gentle
        self.full = full
    }
}
