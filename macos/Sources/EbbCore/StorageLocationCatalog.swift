import Foundation

public struct StorageLocationCatalog: Decodable, Sendable, Equatable {
    public let checkedAt: String
    public let disks: [MountedDisk]
    public let folders: [StorageFolderCandidate]
    public let issues: [StorageDiscoveryIssue]
    public let truncated: Bool

    public init(checkedAt: String, disks: [MountedDisk], folders: [StorageFolderCandidate], issues: [StorageDiscoveryIssue], truncated: Bool) {
        self.checkedAt = checkedAt; self.disks = disks; self.folders = folders
        self.issues = issues; self.truncated = truncated
    }
}
