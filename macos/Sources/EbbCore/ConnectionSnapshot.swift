import Foundation

public struct ConnectionSnapshot: Codable, Sendable, Equatable {
    public let capabilities: [String]
    public let duplicates: DuplicateActivity

    public init(capabilities: [String], duplicates: DuplicateActivity) {
        self.capabilities = capabilities
        self.duplicates = duplicates
    }
}
