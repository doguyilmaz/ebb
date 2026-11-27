import EbbRuntime
import Foundation
@testable import EbbDesktop

@MainActor
enum AppUpdateFixture {
    static func inventory(count: Int = 30, duplicate: Bool = false, long: Bool = false,
                          updated: Set<Int> = [], removed: Set<Int> = [], executable: String = "/owned/bin/brew",
                          metadata: [Int: [String: Any]] = [:]) throws -> BrewInventory {
        var casks: [[String: Any]] = (0..<count).filter { !removed.contains($0) }.map { index in
            let name = long && index == 0 ? String(repeating: "İstanbul 東京 Studio ", count: 8) : "Studio \(String(format: "%04d", index))"
            let isUpdated = updated.contains(index)
            let item: [String: Any] = ["token": "studio-\(index)", "name": [name], "installed": isUpdated ? "2.0.0" : "1.0.0", "version": "2.0.0", "outdated": index % 3 == 0 && !isUpdated, "pinned": false, "disabled": false, "auto_updates": index == 0, "bundle_short_version": isUpdated ? "2.0.0" : "1.1.0", "sha256": String(repeating: "a", count: 64), "artifacts": [["app": [name + ".app"], "target": "/owned/Apps/Studio-\(index).app"]]]
            return item.merging(metadata[index] ?? [:]) { _, override in override }
        }
        casks.append(["token": "owned-font", "name": ["Owned font"], "installed": "1.0.0", "version": "2.0.0", "outdated": true, "artifacts": [["font": ["Owned.otf"], "target": "/owned/Fonts/Owned.otf"]]])
        if duplicate, let first = casks.first { var second = first; second["token"] = "another-owner"; casks.append(second) }
        return try BrewInventory.decode(JSONSerialization.data(withJSONObject: ["formulae": [], "casks": casks]), executable: executable)
    }
    static func catalog(_ inventory: BrewInventory) -> BrewState {
        BrewFixture.state(inventory)
    }
}
