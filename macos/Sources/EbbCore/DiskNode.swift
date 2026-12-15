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

extension DiskNode {
    package func overviewKeeping(_ slots: [Int]) -> DiskNode? {
        guard let children, !slots.isEmpty, slots.allSatisfy(children.indices.contains) else { return nil }
        let kept = Set(slots)
        guard kept.count == slots.count else { return nil }
        var bytes: UInt64 = 0, distinct: UInt64 = 0, count: UInt64 = 0
        for (index, child) in children.enumerated() where !kept.contains(index) {
            guard child.alloc <= .max - bytes, child.unique <= .max - distinct, child.files <= .max - count else { return nil }
            bytes += child.alloc
            distinct += child.unique
            count += child.files
        }
        guard bytes > 0 else { return nil }
        let remainder = DiskNode(id: .max, name: "other", kind: 3, alloc: bytes, unique: distinct,
                                 files: count, modified: nil, other: nil, children: nil,
                                 cloudProtected: nil, ruleProtection: nil, readOnlyVolume: nil)
        return DiskNode(id: id, name: name, kind: kind, alloc: alloc, unique: unique, files: files,
                        modified: modified, other: other, children: slots.map { children[$0] } + [remainder],
                        cloudProtected: cloudProtected, ruleProtection: ruleProtection, readOnlyVolume: readOnlyVolume)
    }
}
