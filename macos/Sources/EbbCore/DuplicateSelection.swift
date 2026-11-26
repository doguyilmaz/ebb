import Foundation

public struct DuplicateSelection: Codable, Sendable, Equatable {
    public struct CopyGroup: Codable, Sendable, Equatable {
        public let keepPath: String
        public let targetPaths: [String]

        public init(keepPath: String, targetPaths: [String]) {
            self.keepPath = keepPath
            self.targetPaths = targetPaths
        }
    }

    public let resultTime: String
    public let keepPaths: [String]
    public let copyGroups: [CopyGroup]?

    public init(resultTime: String, keepPaths: [String]) {
        self.resultTime = resultTime
        self.keepPaths = keepPaths
        copyGroups = nil
    }

    public init(resultTime: String, copyGroups: [CopyGroup]) {
        self.resultTime = resultTime
        keepPaths = []
        self.copyGroups = copyGroups
    }

    public var hasTargets: Bool { copyGroups?.isEmpty == false || !keepPaths.isEmpty }
}
