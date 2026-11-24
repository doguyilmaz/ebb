import EbbCore
import Foundation
@testable import EbbDesktop

enum DenseDiskMapFixture {
    static func configuration(mode: ExplorerMode, reduceMotion: Bool = true) throws -> DiskMapConfiguration {
        let slice = try slice()
        guard let root = slice.root else { throw CocoaError(.coderReadCorrupt) }
        return DiskMapConfiguration(root: root, base: slice.path, mode: mode, unique: false, age: false, now: 0, canGoUp: false, reduceMotion: reduceMotion)
    }
    static func slice(rootName: String = "SampleDisk", folders: [String] = (0..<12).map { "Workspace-\($0)" }) throws -> DiskSlice {
        var children: [[String: Any]] = [], total: UInt64 = 0
        for (folder, name) in folders.enumerated() {
            var files: [[String: Any]] = [], bytes: UInt64 = 0
            for file in 0..<19 {
                let size = UInt64((folder + 1) * (file + 1)) * 1_000_000
                bytes += size
                files.append(["id": 1000 + folder * 19 + file, "name": "Project-\(file).bin", "kind": 1, "alloc": size, "unique": size, "files": 1])
            }
            total += bytes
            children.append(["id": folder + 1, "name": name, "kind": 0, "alloc": bytes, "unique": bytes, "files": 19, "children": files])
        }
        let root: [String: Any] = ["id": 0, "name": rootName, "kind": 0, "alloc": total, "unique": total, "files": folders.count * 19, "children": children]
        return try JSONDecoder().decode(DiskSlice.self, from: JSONSerialization.data(withJSONObject: ["path": "/" + rootName, "root": root]))
    }
}
