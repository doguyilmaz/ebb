import Foundation

public struct SourceLink: Decodable, Sendable, Equatable {
    public let from: String
    public let to: String
    public let bytes: UInt64
}
