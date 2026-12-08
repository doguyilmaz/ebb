import Foundation

enum BrewCaskFixture {
    static func data(paths: [String] = [], selfUpdating: Bool = false, checksum: String? = String(repeating: "a", count: 64), extra: [[String: Any]] = []) throws -> Data {
        var cask: [String: Any] = ["token": "owned-studio", "name": ["Owned Studio"], "installed": "1.0.0", "version": "2.0.0", "outdated": true, "pinned": false, "disabled": false, "auto_updates": selfUpdating, "bundle_short_version": "1.0.0", "bundle_version": "100", "artifacts": paths.map { ["app": [URL(fileURLWithPath: $0).lastPathComponent], "target": $0] as [String: Any] } + extra]
        if let checksum { cask["sha256"] = checksum }
        return try JSONSerialization.data(withJSONObject: ["formulae": [], "casks": [cask]])
    }
    static func root() throws -> URL {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("ebb-cask-owned-" + UUID().uuidString).resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true); return path
    }
    static func app(_ root: URL, name: String = "Owned Studio", version: String = "1.0.0") throws -> URL {
        let path = root.appendingPathComponent(name + ".app"), contents = path.appendingPathComponent("Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let data = try PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier": "com.example.ebb-owned-studio", "CFBundleShortVersionString": version, "CFBundleVersion": "100"], format: .binary, options: 0)
        try data.write(to: contents.appendingPathComponent("Info.plist")); return path
    }
}
