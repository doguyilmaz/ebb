import Foundation

public struct DuplicateProgress: Codable, Sendable, Equatable {
    public let phase: String
    public let done: Int
    public let total: Int
    public let readBytes: UInt64?
    public let totalBytes: UInt64?

    public init(phase: String = "", done: Int = 0, total: Int = 0, readBytes: UInt64? = nil, totalBytes: UInt64? = nil) {
        self.phase = phase
        self.done = done
        self.total = total
        self.readBytes = readBytes
        self.totalBytes = totalBytes
    }
}
