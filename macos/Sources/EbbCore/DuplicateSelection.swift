import Foundation

public struct DuplicateSelection: Codable, Sendable, Equatable {
    public let resultTime: String
    public let keepPaths: [String]

    public init(resultTime: String, keepPaths: [String]) {
        self.resultTime = resultTime
        self.keepPaths = keepPaths
    }
}
