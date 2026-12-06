import Foundation

public struct VolumeCapacity: Codable, Sendable, Equatable {
    public let scanId: String
    public let root: String
    public let checkedAt: String
    public let capacity: UInt64
    public let used: UInt64
    public let free: UInt64

    public init(scanId: String, root: String, checkedAt: String, capacity: UInt64, used: UInt64, free: UInt64) {
        self.scanId = scanId; self.root = root; self.checkedAt = checkedAt
        self.capacity = capacity; self.used = used; self.free = free
    }

    public func matches(_ snapshot: Meta) -> Bool {
        scanId == snapshot.id && root == snapshot.root && capacity > 0 && free <= capacity && used == capacity - free
    }
}
