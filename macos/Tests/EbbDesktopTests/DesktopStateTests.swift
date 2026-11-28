import Combine
import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

@MainActor
final class DesktopStateTests: XCTestCase {
    private func store() throws -> EbbStore {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DesktopURLProtocol.self]
        let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47340/api/v1")!, token: "fixture", session: URLSession(configuration: configuration))
        let store = EbbStore()
        store.connection = .ready(client)
        store.status = Status(version: "0.2.0", scan: ScanState(running: false), last: Meta(id: "scan-1", time: "2026-11-12T10:00:00Z", root: "/scan"), defaultRoot: "/scan", fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
        store.section = .explore
        return store
    }

    func testLateFolderResponseCannotReplaceNewerNavigation() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.holdDetail("tree")
        let store = try store()
        let slow = Task { await store.openFolder("/scan/slow") }
        await DesktopTransport.shared.waitUntilHeld()
        await store.openFolder("/scan/fast")
        await DesktopTransport.shared.release()
        await slow.value
        XCTAssertEqual(store.path, "/scan/fast")
        XCTAssertEqual(store.slice?.path, "/scan/fast")
        XCTAssertFalse(store.loading)
        XCTAssertNil(store.error)
    }

    func testRevisitingFolderUsesCacheAndPreservesSelection() async throws {
        await DesktopTransport.shared.reset()
        let store = try store()
        await store.openFolder("/scan/first")
        store.togglePath("/scan/first/item")
        await store.openFolder("/scan/second")
        await store.openFolder("/scan/first")
        let requests = await DesktopTransport.shared.count("tree")
        XCTAssertEqual(requests, 2)
        XCTAssertEqual(store.slice?.path, "/scan/first")
        XCTAssertTrue(store.selectedPaths.contains("/scan/first/item"))
        XCTAssertFalse(store.loading)
        store.invalidateResults()
        await store.load()
        let refreshed = await DesktopTransport.shared.count("tree")
        XCTAssertEqual(refreshed, 3)
    }

    func testUncachedNavigationKeepsThePresentedFolderUntilTheResponseIsReady() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.holdDetail("tree")
        let store = try store()
        await store.openFolder("/scan/first")
        let previous = store.slice
        let pending = Task { await store.openFolder("/scan/slow") }
        await DesktopTransport.shared.waitUntilHeld()
        XCTAssertEqual(store.path, "/scan/first")
        XCTAssertEqual(store.slice, previous)
        XCTAssertEqual(store.pendingFolderPath, "/scan/slow")
        var publishedDestination = false
        let publication = store.$slice.sink { [weak store] slice in
            guard slice?.path == "/scan/slow" else { return }
            publishedDestination = true
            XCTAssertNil(store?.pendingFolderPath, "The ready map must not still present its opening feedback.")
        }
        defer { publication.cancel() }
        await DesktopTransport.shared.release()
        await pending.value
        XCTAssertTrue(publishedDestination)
        XCTAssertEqual(store.path, "/scan/slow")
        XCTAssertEqual(store.slice?.path, "/scan/slow")
        XCTAssertNil(store.pendingFolderPath)
    }

    func testLeavingPendingFolderForCachedPageClearsTheOpeningState() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.holdDetail("tree")
        let store = try store()
        store.section = .history
        await store.load()
        store.section = .explore
        await store.openFolder("/scan/first")
        let pending = Task { await store.openFolder("/scan/slow") }
        await DesktopTransport.shared.waitUntilHeld()
        store.section = .history
        await store.load()
        XCTAssertNil(store.pendingFolderPath)
        XCTAssertFalse(store.loading)
        await DesktopTransport.shared.release()
        await pending.value
        store.section = .explore
        await store.load()
        XCTAssertEqual(store.path, "/scan/first")
        XCTAssertEqual(store.slice?.path, "/scan/first")
        XCTAssertNil(store.error)
    }

    func testOverviewDoesNotRequestHistoryUntilComparisonIsOpened() async throws {
        await DesktopTransport.shared.reset()
        let store = try store()
        store.section = .overview
        await store.load()
        XCTAssertNotNil(store.overviewSlice)
        XCTAssertNotNil(store.ages)
        XCTAssertNil(store.latestDiff)
        XCTAssertFalse(store.loading)
        XCTAssertTrue(store.pages.loadedSections.contains(.overview))
        let before = await DesktopTransport.shared.count("diff")
        XCTAssertEqual(before, 0)

        await DesktopTransport.shared.holdComparison()
        let comparison = Task { await store.loadOverviewComparison() }
        await DesktopTransport.shared.waitUntilHeld()
        XCTAssertNil(store.latestDiff)
        XCTAssertFalse(store.loading)
        await DesktopTransport.shared.release()
        await comparison.value
        XCTAssertNotNil(store.latestDiff)
        await store.loadOverviewComparison()
        let after = await DesktopTransport.shared.count("diff")
        XCTAssertEqual(after, 1)
    }

    func testCancelledLargeFileFilterDoesNotLeaveTheCachedTableDisabled() async throws {
        await DesktopTransport.shared.reset()
        let store = try store()
        let client = try XCTUnwrap(store.client)
        let state = store.exploreState
        func query(_ path: String) -> LargeFilesQuery {
            LargeFilesQuery(path: path, scanID: "owned", revision: 0, client: ObjectIdentifier(client),
                            minimumBytes: 100 << 20, olderThanDays: 0)
        }
        let first = query("/scan/first")
        let slow = query("/scan/slow")
        await state.loadLargeFiles(client: client, query: first)
        let pending = Task { await state.loadLargeFiles(client: client, query: slow) }
        await DesktopTransport.shared.waitUntilHeld()
        pending.cancel()
        await DesktopTransport.shared.release()
        await pending.value
        await state.loadLargeFiles(client: client, query: first)
        XCTAssertEqual(state.largeFiles.items(for: first)?.first?.path, "/scan/first/item")
        XCTAssertNil(state.largeFiles.items(for: slow))
        let requests = await DesktopTransport.shared.count("files")
        XCTAssertEqual(requests, 2, "Returning to the existing query does not repeat its I/O.")
    }

    func testRetiredLargeFileResponsesAndDifferentFoldersAreRejected() async throws {
        await DesktopTransport.shared.reset()
        let store = try store()
        let client = try XCTUnwrap(store.client)
        let state = store.exploreState
        func query(_ path: String, revision: Int = 0) -> LargeFilesQuery {
            LargeFilesQuery(path: path, scanID: "owned", revision: revision, client: ObjectIdentifier(client),
                            minimumBytes: 100 << 20, olderThanDays: 0)
        }
        let slow = query("/scan/slow")
        let retired = Task { await state.loadLargeFiles(client: client, query: slow) }
        await DesktopTransport.shared.waitUntilHeld()
        store.invalidateResults()
        let current = query("/scan/current", revision: store.resultsRevision)
        await state.loadLargeFiles(client: client, query: current)
        await DesktopTransport.shared.release()
        await retired.value
        XCTAssertEqual(state.largeFiles.items(for: current)?.first?.path, "/scan/current/item")
        XCTAssertNil(state.largeFiles.items(for: slow))

        let requested = query("/scan/expected", revision: store.resultsRevision)
        await DesktopTransport.shared.reportFiles(at: "/scan/other")
        await state.loadLargeFiles(client: client, query: requested)
        XCTAssertNil(state.largeFiles.items(for: requested))
        XCTAssertNotNil(state.largeFiles.failure(for: requested))
        XCTAssertNil(state.largeFiles.items(for: current))
        await DesktopTransport.shared.reportFiles(at: nil)
    }

    func testCachedSectionDoesNotRefetchUntilExplicitRefresh() async throws {
        await DesktopTransport.shared.reset()
        let store = try store()
        store.section = .history
        await store.load()
        store.section = .activity
        await store.load()
        store.section = .history
        await store.load()
        let before = await DesktopTransport.shared.count("history")
        XCTAssertEqual(before, 1)
        await store.load(force: true)
        let after = await DesktopTransport.shared.count("history")
        XCTAssertEqual(after, 2)
    }

    func testProgressDoesNotInvalidateTheWholeWorkspace() throws {
        let store = try store()
        var workspaceUpdates = 0
        var progressUpdates = 0
        let first = store.objectWillChange.sink { workspaceUpdates += 1 }
        let second = store.liveScan.objectWillChange.sink { progressUpdates += 1 }
        for count in 1...100 { store.liveScan.progress = EbbCore.Progress(files: UInt64(count)) }
        XCTAssertEqual(workspaceUpdates, 0)
        XCTAssertEqual(progressUpdates, 100)
        withExtendedLifetime((first, second)) {}
    }

    func testCompletedScanInvalidatesAllCachedSectionsAndFiles() async throws {
        await DesktopTransport.shared.reset()
        let store = try store()
        store.section = .history
        await store.load()
        let old = try XCTUnwrap(store.status)
        store.accept(Status(version: old.version, scan: ScanState(running: false), last: Meta(id: "scan-2", time: "2026-11-12T11:00:00Z", root: "/scan"), defaultRoot: old.defaultRoot, fullDiskAccess: true, access: old.access, askAvailable: false, sandboxed: true))
        XCTAssertEqual(store.resultsRevision, 1)
        await store.load()
        let requests = await DesktopTransport.shared.count("history")
        XCTAssertEqual(requests, 2)
    }

    func testNewScanRootClearsActionsAndFiguresFromThePreviousRoot() throws {
        let store = try store()
        store.apps = [.init(name: "Old app", bundleId: "com.example.old", path: "/scan/Old.app", bytes: 100, alloc: 100, apple: false, rootOwned: false, executable: "Old")]
        store.supportsAppRemovalSelection = true
        let finding = FindingView(id: "old", ruleId: "old", title: "Old data", category: "cache", safety: "caution", bytes: 100, alloc: 100, why: "Fixture", impact: "Fixture")
        store.findings = [finding]
        store.findingsState.all = [finding]
        store.reclaimable = 100
        store.ages = try JSONDecoder().decode(AgeDistribution.self, from: Data(#"{"path":"/scan","buckets":[]}"#.utf8))
        let old = try XCTUnwrap(store.status)
        store.accept(Status(version: old.version, scan: ScanState(running: false), last: Meta(id: "other", time: "2026-11-12T11:00:00Z", root: "/other"), defaultRoot: old.defaultRoot, fullDiskAccess: true, access: old.access, askAvailable: false, sandboxed: true))
        XCTAssertTrue(store.apps.isEmpty)
        XCTAssertFalse(store.supportsAppRemovalSelection)
        XCTAssertTrue(store.findings.isEmpty)
        XCTAssertTrue(store.findingsState.all.isEmpty)
        XCTAssertEqual(store.reclaimable, 0)
        XCTAssertNil(store.ages)
    }

    func testNewSnapshotClearsThePreviousHistoryComparisonBeforeReloading() throws {
        let store = try store()
        let old = try XCTUnwrap(store.status)
        store.latestDiff = DiffResponse(to: try XCTUnwrap(old.last))
        store.accept(Status(version: old.version, scan: ScanState(running: false), last: Meta(id: "scan-2", time: "2026-11-12T11:00:00Z", root: "/scan"), defaultRoot: old.defaultRoot, fullDiskAccess: true, access: old.access, askAvailable: false, sandboxed: true))
        XCTAssertNil(store.latestDiff)
    }

    func testPollingLoadsNewSnapshotWhenTheEventStreamMissesIt() async throws {
        await DesktopTransport.shared.reset()
        let store = try store()
        store.section = .history
        await store.load()
        let old = try XCTUnwrap(store.status)
        let newer = Status(version: old.version, scan: ScanState(running: false), last: Meta(id: "scan-2", time: "2026-11-12T11:00:00Z", root: "/scan"), defaultRoot: old.defaultRoot, fullDiskAccess: true, access: old.access, askAvailable: false, sandboxed: true)
        await store.reconcile(newer)
        await store.reconcile(newer)
        let requests = await DesktopTransport.shared.count("history")
        XCTAssertEqual(requests, 2)
    }

    func testDuplicateProgressAndCompletionWorkOutsideDuplicateSection() async throws {
        await DesktopTransport.shared.reset()
        let store = try store()
        store.section = .history
        try await store.receive(EbbEvent(name: "duplicates.progress", data: Data(#"{"phase":"hashing","done":2,"total":10}"#.utf8)))
        XCTAssertTrue(store.duplicateRunning)
        XCTAssertEqual(store.liveOperations.duplicates?.done, 2)
        try await store.receive(EbbEvent(name: "duplicates.done", data: Data()))
        XCTAssertFalse(store.duplicateRunning)
        XCTAssertNil(store.liveOperations.duplicates)
    }

    func testExpandedExplorerKeepsItsNavigationAndSelection() async throws {
        await DesktopTransport.shared.reset()
        let store = try store()
        store.expandedChart = .explorer
        store.selectedPaths = ["/scan/keep"]
        await store.openFolder("/scan/nested")
        XCTAssertEqual(store.expandedChart, .explorer)
        XCTAssertEqual(store.path, "/scan/nested")
        XCTAssertEqual(store.slice?.path, "/scan/nested")
        XCTAssertEqual(store.selectedPaths, ["/scan/keep"])
    }

    func testSectionAndScanRootChangesDismissExpandedCharts() throws {
        let store = try store()
        store.expandedChart = .explorer
        store.section = .findings
        XCTAssertNil(store.expandedChart)
        store.section = .overview
        store.expandedChart = .ages
        store.section = .overview
        XCTAssertEqual(store.expandedChart, .ages)
        let old = try XCTUnwrap(store.status)
        store.accept(Status(version: old.version, scan: ScanState(running: false), last: Meta(id: "another-root", time: "2026-11-12T11:00:00Z", root: "/other"), defaultRoot: old.defaultRoot, fullDiskAccess: true, access: old.access, askAvailable: false, sandboxed: true))
        XCTAssertNil(store.expandedChart)
    }

    func testSettingsRefreshPreservesUnsavedDraft() throws {
        let state = PreferencesState()
        let initial = EbbCore.Settings(root: "/first", threads: 0, staleDays: 90, largeFile: "1GB", backgroundScans: true, lowSpaceGb: 20)
        state.accept(initial)
        state.root = "/my-draft"
        state.accept(initial)
        XCTAssertEqual(state.root, "/my-draft")
        XCTAssertTrue(state.dirty)
        state.accept(try XCTUnwrap(state.draft), force: true)
        XCTAssertFalse(state.dirty)
    }
    func testSelectiveRemovalRefusesAnOlderSharedEngineBeforePostingAPlan() async throws {
        await DesktopTransport.shared.reset()
        let store = try store()
        await store.plan(.init(app: "/Applications/Example.app", appPaths: ["/Applications/Example.app"], source: "native-apps"))
        let plans = await DesktopTransport.shared.count("plans")
        XCTAssertEqual(plans, 0)
        XCTAssertFalse(store.supportsAppRemovalSelection)
        XCTAssertTrue(store.error?.contains("updated ebb engine") == true)
        XCTAssertNil(store.reviewPlan)
    }

}
