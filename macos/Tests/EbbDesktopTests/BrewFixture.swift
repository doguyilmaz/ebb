import EbbCore
import EbbRuntime
import Foundation
@testable import EbbDesktop
@testable import EbbRuntime

@MainActor
enum BrewFixture {
    static func inventory(count: Int = 30, long: Bool = false, refreshed: Bool = false, summary: String? = nil, firstVersions: [String]? = nil, firstPinned: Bool = false,
                          installation: BrewInstallation = .appleSilicon) throws -> BrewInventory {
        try BrewInventory.decode(inventoryData(count: count, long: long, summary: summary, firstVersions: firstVersions, firstPinned: firstPinned),
            executable: installation.executable, readAt: Date(timeIntervalSince1970: 1_794_700_000),
            catalogRefreshedAt: refreshed ? Date(timeIntervalSince1970: 1_794_700_000) : nil)
    }

    static func inventoryData(count: Int, long: Bool = false, summary: String? = nil, firstVersions: [String]? = nil, firstPinned: Bool = false) throws -> Data {
        let description = summary ?? (long ? String(repeating: "Archive tools for İstanbul and 東京. ", count: 60) : "Tools for a smaller, organized workspace.")
        let defaultVersions = [long ? String(repeating: "1.0.0-20261115+", count: 10) : "1.0.0"]
        let formulae: [[String: Any]] = (0..<count).map { index in
            ["name": index == 0 && long ? String(repeating: "archive-workspace-", count: 12) : "tool-\(String(format: "%04d", index))", "full_name": "studio/tools/tool-\(index)",
             "desc": description,
             "installed": (index == 0 ? firstVersions ?? defaultVersions : defaultVersions).map { ["version": $0] }, "versions": ["stable": "2.0.0"], "revision": 0,
             "outdated": index % 3 == 0 && (index != 0 || firstVersions?.contains("2.0.0") != true), "pinned": index == 3 || index == 0 && firstPinned, "disabled": index == 6, "dependencies": long ? (0..<70).map { "dependency-\($0)" } : ["libarchive"]]
        }
        let casks: [[String: Any]] = count == 0 ? [] : [["token": "cloud-studio", "name": ["Cloud Studio"], "installed": "4.0.0", "version": "5.0.0", "outdated": true, "auto_updates": true, "pinned": false, "disabled": false], ["token": "cloud-tools", "name": ["Cloud Tools"], "installed": "latest", "version": "latest", "outdated": false, "auto_updates": false]]
        return try JSONSerialization.data(withJSONObject: ["formulae": formulae, "casks": casks])
    }
    static func state(_ inventory: BrewInventory) -> BrewState {
        BrewState(read: { inventory }, prepare: { BrewReview(executable: inventory.executable, package: $0) }, perform: { _ in inventory })
    }
    static func store(_ state: BrewState, demo: Bool = false) -> EbbStore {
        let store = EbbStore(brewState: state); store.section = .homebrew
        store.status = Status(version: "0.8.30", scan: ScanState(running: false), defaultRoot: "/SampleDisk", fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: demo)
        return store
    }
}
