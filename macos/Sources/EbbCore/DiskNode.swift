import Foundation

public struct DiskNode: Decodable, Sendable, Equatable, Identifiable {
    public let id: UInt64
    public let name: String
    public let kind: Int
    public let alloc: UInt64
    public let unique: UInt64
    public let files: UInt64
    public let modified: Int64?
    public let other: Int?
    public let children: [DiskNode]?
    public let cloudProtected: Bool?
    public let ruleProtection: String?
    public let readOnlyVolume: Bool?

    public var cleanupProtection: CleanupProtection? {
        CleanupProtection(cloud: cloudProtected == true, rule: ruleProtection, readOnlyVolume: readOnlyVolume == true)
    }
}
