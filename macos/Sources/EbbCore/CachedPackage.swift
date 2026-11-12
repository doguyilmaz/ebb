import Foundation

public struct CachedPackage: Decodable, Sendable, Equatable, Identifiable {
    public let name: String
    public let versions: [String]?
    public let bytes: UInt64
    public var id: String { name }
}
