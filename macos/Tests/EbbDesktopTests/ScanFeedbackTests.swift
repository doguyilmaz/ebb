import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

@MainActor
final class ScanFeedbackTests: XCTestCase {
    private func store() throws -> EbbStore {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DesktopURLProtocol.self]
        let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47340/api/v1")!, token: "fixture", session: URLSession(configuration: configuration))
        let store = EbbStore()
        store.connection = .ready(client)
        store.status = Status(version: "0.4.0", scan: ScanState(running: false), last: Meta(id: "old-scan", time: "2026-11-12T10:00:00Z", root: "/scan"), defaultRoot: "/scan", fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true)
        store.section = .explore
        return store
    }

    func testPrimaryScanRequestsAFullEnumerationAndLeavesACompletionResult() async throws {
        await DesktopTransport.shared.reset()
        let store = try store()
        await store.scan()
        let request = await DesktopTransport.shared.lastScanRequest()
        XCTAssertEqual(request?.full, true)
        XCTAssertEqual(store.liveScan.command, .idle)
        XCTAssertFalse(store.scanRunning)
        XCTAssertEqual(ScanSummary(try XCTUnwrap(store.status?.last)).title, "Full scan complete")
    }

    func testExplicitChangeCheckExplainsAnInstantUnchangedResult() async throws {
        await DesktopTransport.shared.reset()
        let store = try store()
        await store.scan(full: false)
        let request = await DesktopTransport.shared.lastScanRequest()
        XCTAssertEqual(request?.full, false)
        XCTAssertEqual(ScanSummary(try XCTUnwrap(store.status?.last)).title, "No changes reported")
        XCTAssertNil(store.error)
    }

    func testChangedFolderResultDoesNotClaimAFullScan() {
        let summary = ScanSummary(Meta(id: "quick", time: "2026-11-13T12:00:00Z", root: "/scan", files: 42, incremental: true, changed: 3))
        XCTAssertEqual(summary.title, "Change check complete")
        XCTAssertTrue(summary.detail.contains("3 folders rechecked"))
    }

    func testOmittedZeroChangedCountExplainsAnUnchangedScan() throws {
        let meta = try JSONDecoder().decode(Meta.self, from: Data(#"{"id":"quick","time":"2026-11-13T12:00:00Z","root":"/scan","incremental":true,"used":0,"free":0,"scanned":0,"elapsed":0,"dirs":0,"files":0}"#.utf8))
        XCTAssertEqual(ScanSummary(meta).title, "No changes reported")
        XCTAssertTrue(ScanSummary(meta).explanation.contains("Use Scan"))
        XCTAssertFalse(ScanSummary(meta).explanation.contains("still current"))
    }

    func testMissingResultIdentifiesTheRequestedLocationAndMode() async throws {
        for full in [false, true] {
            await DesktopTransport.shared.reset()
            await DesktopTransport.shared.retainOldScan()
            let store = try store()
            let previous = store.status?.last
            await store.scan(root: "/other", full: full)
            let notice = try XCTUnwrap(store.liveScan.displayedNotice)
            XCTAssertEqual(notice, .unconfirmed(full ? .full : .changes, root: "/other"))
            XCTAssertEqual(notice.contextLocation, "/other")
            XCTAssertEqual(store.status?.last, previous)
            XCTAssertNil(store.error)
            XCTAssertEqual(store.liveScan.command, .idle)
            let unchanged = try XCTUnwrap(store.status)
            store.accept(unchanged)
            XCTAssertEqual(store.liveScan.displayedNotice, notice)
            await DesktopTransport.shared.reset()
            await store.scan(full: full)
            XCTAssertNil(store.liveScan.displayedNotice)
            XCTAssertNotEqual(store.status?.last, previous)
        }
    }

    func testAnotherClientsStopSurvivesAStatusRefreshAndClearsOnRetry() throws {
        let store = try store()
        let baseline = try XCTUnwrap(store.status)
        func status(running: Bool = false, stopped: Bool) -> Status {
            Status(version: baseline.version, scan: ScanState(running: running, stopped: stopped, root: "/other"),
                   last: baseline.last, defaultRoot: baseline.defaultRoot, fullDiskAccess: true,
                   access: baseline.access, askAvailable: false, sandboxed: true)
        }
        store.progress = EbbCore.Progress(files: 12)
        store.accept(status(stopped: true))
        XCTAssertTrue(store.liveScan.stopped)
        XCTAssertNil(store.progress)
        XCTAssertNil(store.error)
        XCTAssertEqual(store.status?.last, baseline.last)
        store.accept(status(stopped: true))
        XCTAssertTrue(store.liveScan.stopped)
        store.accept(status(running: true, stopped: false))
        XCTAssertFalse(store.liveScan.stopped)
        store.liveScan.stopRequested = true
        store.accept(status(stopped: false))
        XCTAssertFalse(store.liveScan.stopped)
        XCTAssertFalse(store.liveScan.stopRequested)
    }

    func testStoppingAScanKeepsItsResultWithoutAnErrorAlert() throws {
        let store = try store()
        let current = try XCTUnwrap(store.status)
        store.progress = EbbCore.Progress(files: 12)
        store.accept(Status(version: current.version, scan: ScanState(running: false, error: "context canceled"), last: current.last, defaultRoot: current.defaultRoot, fullDiskAccess: true, access: current.access, askAvailable: false, sandboxed: true))
        XCTAssertNil(store.error)
        XCTAssertNil(store.progress)
        XCTAssertEqual(store.status?.last?.id, "old-scan")
        XCTAssertTrue(store.liveScan.stopped)
    }

    func testStopAcknowledgementExplainsThatPreviousResultsWereKept() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.retainOldScan()
        let store = try store()
        await store.stopScan()
        XCTAssertTrue(store.liveScan.stopped)
        XCTAssertEqual(store.status?.last?.id, "old-scan")
        XCTAssertNil(store.error)
    }

    func testBusyEngineKeepsResultsAndSelectionWithoutAnErrorAlert() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.rejectScan()
        let store = try store()
        store.selectedPaths = ["/scan/keep.mov"]
        let previous = store.status?.last
        let revision = store.resultsRevision
        await store.scan()
        XCTAssertNil(store.error)
        XCTAssertEqual(store.liveScan.notice, .operationBusy)
        XCTAssertEqual(store.status?.last, previous)
        XCTAssertEqual(store.resultsRevision, revision)
        XCTAssertEqual(store.selectedPaths, ["/scan/keep.mov"])
        XCTAssertEqual(store.section, .explore)
        XCTAssertEqual(store.liveScan.command, .idle)
        XCTAssertNil(store.busyAction)
        XCTAssertFalse(store.working)
        let statusRequests = await DesktopTransport.shared.count("status")
        XCTAssertEqual(statusRequests, 0)
    }

    func testScanCanBeRetriedAfterBusyRefusal() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.rejectScan()
        let store = try store()
        await store.scan()
        await DesktopTransport.shared.allowScan()
        await store.scan()
        XCTAssertNil(store.liveScan.notice)
        XCTAssertNil(store.error)
        XCTAssertEqual(store.status?.last?.id, "new-scan")
        XCTAssertEqual(store.liveScan.command, .idle)
    }

    func testUnrelatedConflictIsStillReportedAsAnError() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.rejectScan(code: "unrelated-conflict")
        let store = try store()
        await store.scan()
        XCTAssertNotNil(store.error)
        XCTAssertNil(store.liveScan.notice)
        XCTAssertEqual(store.status?.last?.id, "old-scan")
    }

    func testServiceChangeRefusalKeepsTheScanUsableWithoutAModal() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.rejectScan(code: "engine-updating")
        let store = try store()
        store.selectedPaths = ["/scan/keep.mov"]
        await store.scan()
        XCTAssertNil(store.error)
        XCTAssertEqual(store.liveScan.notice, .serviceChanging)
        XCTAssertEqual(store.status?.last?.id, "old-scan")
        XCTAssertEqual(store.selectedPaths, ["/scan/keep.mov"])
        XCTAssertEqual(store.liveScan.command, .idle)
        XCTAssertFalse(store.working)
    }
}
