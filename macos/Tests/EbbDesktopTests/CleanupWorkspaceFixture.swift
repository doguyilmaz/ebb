import EbbCore
import Foundation
@testable import EbbDesktop

@MainActor
enum CleanupWorkspaceFixture {
    static func protectedFindings() -> (mixed: FindingView, kept: FindingView) {
        let protected = Target(path: "/scan/Studio [A]/" + String(repeating: "Arşiv-東京-", count: 9) + "Previews",
            bytes: 64 * 1_048_576, alloc: 64 * 1_048_576, protection: "rule")
        let eligible = Target(path: "/scan/Studio A/Previews", bytes: 8 * 1_048_576, alloc: 8 * 1_048_576)
        let mixed = FindingView(id: "mixed", ruleId: "cache", title: "Studio previews", category: "app-cache", safety: "regenerable",
            bytes: protected.bytes + eligible.bytes, alloc: protected.alloc + eligible.alloc, targets: [protected, eligible],
            why: "Generated previews.", impact: "The app can rebuild them.", actions: [.init(kind: "trash")],
            protection: .init(keptLocations: 1, reviewBytes: eligible.bytes))
        let kept = FindingView(id: "kept", ruleId: "cache", title: "Protected project cache", category: "app-cache", safety: "regenerable",
            bytes: protected.bytes, alloc: protected.alloc, targets: [protected],
            why: "Generated previews.", impact: "The app can rebuild them.", actions: [.init(kind: "delete")],
            protection: .init(keptLocations: 1, reviewBytes: 0))
        return (mixed, kept)
    }

    static func findings(targetCount: Int = 80, long: Bool = false) -> [FindingView] {
        let targets = (0..<targetCount).map { Target(path: "/Users/sample/Library/Caches/com.example.ArchiveStudio/Preview-\($0)/thumbnail.data", bytes: UInt64($0 + 1) * 4096, alloc: UInt64($0 + 1) * 4096) }
        return [
            FindingView(id: "cache-previews", ruleId: "app-cache", title: long ? String(repeating: "Archive Studio — Müşteri arşivi 東京 ", count: 8) : "Archive Studio previews", category: "app-cache", owner: "Archive Studio", safety: "regenerable", bytes: 671_088_640, alloc: 704_643_072, targets: targets, why: "Archive Studio keeps generated previews here so it can open your projects faster.", impact: "The app will rebuild previews when you open the projects again. Your original projects stay in place.", evidence: (1...9).map { "Generated preview evidence \($0)" }, actions: [.init(kind: "trash", hint: "Close Archive Studio before removing its previews.")], notes: long ? String(repeating: "Some projects may need their previews rebuilt. ", count: 40) : "You may notice a slower first open after removing these previews."),
            FindingView(id: "cache-downloads", ruleId: "app-cache", title: "Media Studio download cache", category: "app-cache", owner: "Media Studio", safety: "caution", bytes: 134_217_728, alloc: 134_217_728, targets: [.init(path: "/Users/sample/Library/Caches/Media Studio", bytes: 134_217_728, alloc: 134_217_728)], why: "Downloaded copies may be used for offline playback.", impact: "Offline copies may need to be downloaded again.", actions: [.init(kind: "trash")]),
            FindingView(id: "cache-ignored", ruleId: "app-cache", title: "Keep these previews", category: "app-cache", safety: "regenerable", bytes: 1_048_576, alloc: 1_048_576, why: "Previews you chose to keep.", impact: "Previews would be rebuilt.", actions: [.init(kind: "trash")], ignored: true),
            FindingView(id: "installers", ruleId: "installers", title: "Downloaded installers", category: "installer", safety: "caution", bytes: 1_073_741_824, alloc: 1_073_741_824, targets: [.init(path: "/Users/sample/Downloads/Archive Studio.dmg", bytes: 1_073_741_824, alloc: 1_073_741_824)], why: "The installed app no longer needs its downloaded installer.", impact: "You would need to download it again to reinstall.", actions: [.init(kind: "trash")]),
            FindingView(id: "personal", ruleId: "personal", title: "Project archives", category: "user-data", safety: "user-data", bytes: 50, alloc: 50, why: "These are your own project archives.", impact: "Keep anything you still need.", actions: [.init(kind: "manual")]),
            FindingView(id: "legacy-personal", ruleId: "personal", title: "Older personal-data label", category: "user-data", safety: "userdata", bytes: 70, alloc: 70, why: "Personal files from an older result format.", impact: "Review in the owning app.", actions: [.init(kind: "manual")]),
            FindingView(id: "system", ruleId: "system", title: "Managed snapshots", category: "snapshot", safety: "system", bytes: 90, alloc: 90, why: "macOS manages these snapshots.", impact: "Use the system’s own controls.", actions: [.init(kind: "manual")])
        ]
    }

    static func store(long: Bool = false, ignored: Bool = false) -> EbbStore {
        let store = EbbStore()
        let all = findings(long: long)
        store.findings = all.filter { !$0.ignored }
        store.findingsState.all = all
        store.findingsState.showIgnored = ignored
        return store
    }
}
