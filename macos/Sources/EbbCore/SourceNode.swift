import Foundation

public struct SourceNode: Decodable, Sendable, Equatable, Identifiable {
    public let id: String
    public let label: String
    public let column: Int
    public let bytes: UInt64
    public let path: String?
}
