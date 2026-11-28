import EbbCore
import Foundation

enum StoragePickerFixture {
    static func data(identity: String = "1:2", state: String = "observed", count: Int = 3,
                     diskIdentity: String? = "mac1:1:2:0:fixture", cleanupProtected: Bool? = nil,
                     folderRoot: String = "/Users/Fixture/Library/CloudStorage/Studio/Projects/Design archive and working documents",
                     includeExternalDisk: Bool = true, reason: String? = nil) throws -> Data {
        var folders: [[String: Any]] = (0..<count).map { index in
            ["name": index == 0 ? "Studio documents and illustration archive with a deliberately long name" : "Cloud folder \(index)",
             "path": folderRoot + "/Folder \(index)",
             "state": state, "origin": "file-provider-container", "observation": ["identity": identity + "-\(index)", "nativeSyncRoot": true]]
        }
        for index in folders.indices {
            folders[index]["cleanupProtected"] = cleanupProtected
            folders[index]["reason"] = reason
            if state == "unverified" { folders[index].removeValue(forKey: "observation") }
        }
        var disks: [[String: Any]] = [
            ["name": "This Mac", "path": "/System/Volumes/Data", "capacity": 1_000_000_000_000, "free": 230_000_000_000, "boot": true, "readOnly": false, "network": false, "fs": "apfs"],
            ["name": "Studio Archive", "path": "/Volumes/Studio Archive", "capacity": 2_000_000_000_000, "free": 930_000_000_000, "boot": false, "readOnly": true, "network": false, "fs": "apfs"]
        ]
        if !includeExternalDisk { disks.removeLast() }
        for index in disks.indices { disks[index]["scanIdentity"] = diskIdentity.map { $0 + "-\(index)" } }
        return try JSONSerialization.data(withJSONObject: ["checkedAt": "2026-11-16T12:00:00Z", "disks": disks,
            "folders": folders, "issues": [], "truncated": false])
    }

    static func catalog(state: String = "observed", count: Int = 3, cleanupProtected: Bool? = nil) throws -> StorageLocationCatalog {
        try JSONDecoder().decode(StorageLocationCatalog.self, from: data(state: state, count: count, cleanupProtected: cleanupProtected))
    }
}
