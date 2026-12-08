import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

@MainActor
final class EngineReconnectTests: XCTestCase {
    func testReconnectRechecksCapabilitiesEvenWhenTheSavedScanIsUnchanged() async throws {
        for supported in [false, true] {
            await DesktopTransport.shared.reset()
            await DesktopTransport.shared.setCapabilities(supported ? ["selective-app-removal-v1"] : nil)
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [DesktopURLProtocol.self]
            let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47340/api/v1")!, token: "fixture", session: URLSession(configuration: configuration))
            let store = EbbStore(connectionProvider: { client })
            store.connection = .ready(client)
            store.status = try await client.get("/status")
            store.section = .apps
            store.supportsAppRemovalSelection = !supported
            store.supportsVerifiedDuplicateRemoval = true
            store.pages.loadedSections.insert(.apps)
            store.selectedPaths = ["/scan/keep-selection"]
            store.progress = Progress(files: 12)
            await store.reconnect()
            XCTAssertFalse(store.supportsAppRemovalSelection)
            XCTAssertFalse(store.supportsVerifiedDuplicateRemoval)
            XCTAssertFalse(store.pages.loadedSections.contains(.apps))
            XCTAssertEqual(store.selectedPaths, ["/scan/keep-selection"])
            XCTAssertNil(store.progress)
            await store.load()
            let healthRequests = await DesktopTransport.shared.count("health")
            XCTAssertEqual(healthRequests, 1)
            XCTAssertEqual(store.supportsAppRemovalSelection, supported)
            store.accept(Status(version: "0.8.8", scan: ScanState(running: false), last: Meta(id: "next-root", time: "2026-11-14T03:00:00Z", root: "/next"), defaultRoot: "/next", fullDiskAccess: true, access: Access(kind: "app"), askAvailable: false, sandboxed: true))
            XCTAssertFalse(store.supportsAppRemovalSelection)
            await store.load()
            XCTAssertEqual(store.supportsAppRemovalSelection, supported)
            let afterRootChange = await DesktopTransport.shared.count("health")
            XCTAssertEqual(afterRootChange, 1)
            await store.stop()
        }
    }

    func testReconnectDoesNotInterruptAnActionBeingReviewedOrExecuted() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DesktopURLProtocol.self]
        let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47340/api/v1")!, token: "fixture", session: URLSession(configuration: configuration))
        var connections = 0
        let store = EbbStore(connectionProvider: { connections += 1; return client })
        store.connection = .ready(client)
        store.cleaning = true
        await store.reconnect()
        XCTAssertEqual(connections, 0)
        XCTAssertTrue(store.client === client)
        store.cleaning = false
        store.busyAction = "Preparing review"
        await store.reconnect()
        XCTAssertEqual(connections, 0)
        XCTAssertTrue(store.client === client)
    }

    func testConnectingDiscoversARunningDuplicateSearchOutsideItsPage() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.runDuplicateSearch()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DesktopURLProtocol.self]
        let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47340/api/v1")!, token: "fixture", session: URLSession(configuration: configuration))
        let store = EbbStore(connectionProvider: { client })
        await store.connect()
        XCTAssertEqual(store.section, .overview)
        XCTAssertTrue(store.duplicateRunning)
        XCTAssertTrue(store.working)
        let historyReads = await DesktopTransport.shared.count("duplicates")
        XCTAssertEqual(historyReads, 0)
        await store.stop()
    }

    func testCancellingOneWindowDoesNotCancelTheSharedConnection() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.holdStatus()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DesktopURLProtocol.self]
        let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47340/api/v1")!, token: "fixture", session: URLSession(configuration: configuration))
        var attempts = 0
        let store = EbbStore(connectionProvider: { attempts += 1; return client })
        let firstWindow = Task { await store.connect() }
        await DesktopTransport.shared.waitUntilHeld()
        firstWindow.cancel()
        let secondWindow = Task { await store.connect() }
        await DesktopTransport.shared.release()
        await firstWindow.value
        await secondWindow.value
        XCTAssertTrue(store.client === client)
        XCTAssertEqual(attempts, 1)
        await store.stop()
    }
}
