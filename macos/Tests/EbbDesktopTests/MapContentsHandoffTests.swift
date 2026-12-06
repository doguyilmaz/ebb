import Foundation
import Testing
@testable import EbbDesktop

@MainActor
struct MapContentsHandoffTests {
    @Test func browsingASummaryRestoresTheWorkspaceWithoutChangingCleanupSelection() async throws {
        let suite = "ebb.map-handoff-test.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(ExplorerMode.icicle.rawValue, forKey: "explore.mode")
        let store = EbbStore()
        store.section = .overview
        store.path = "/SampleDisk"
        store.expandedChart = .overviewMap
        store.exploreState.setFileFilter("previous search", at: "/SampleDisk")
        store.exploreState.setFileFilter("earlier child search", at: "/SampleDisk/Work")
        store.selectedPaths = ["/SampleDisk/Keep.dat"]
        await store.showFolderContents("/SampleDisk/Work", defaults: defaults)
        #expect(defaults.string(forKey: "explore.mode") == ExplorerMode.list.rawValue)
        #expect(store.section == .explore)
        #expect(store.pendingFolderPath == "/SampleDisk/Work")
        #expect(store.expandedChart == nil)
        #expect(store.exploreState.fileFilter(at: "/SampleDisk/Work").isEmpty)
        #expect(store.exploreState.fileFilter(at: "/SampleDisk") == "previous search")
        #expect(store.selectedPaths == ["/SampleDisk/Keep.dat"])
    }
}
