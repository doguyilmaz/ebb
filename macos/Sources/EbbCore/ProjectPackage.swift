import Foundation

public struct ProjectPackage: Decodable, Sendable, Equatable, Identifiable {
    public let name: String
    public let bytes: UInt64
    public let copies: Int
    public let versions: [String]?
    public let projects: [String]
    public var id: String { name }
}
