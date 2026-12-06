import Foundation

public struct AgeBucket: Decodable, Sendable, Equatable {
    public let label: String
    public let days: Int
    public let bytes: UInt64
}
