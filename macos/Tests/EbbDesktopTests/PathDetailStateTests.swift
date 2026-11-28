import EbbCore
import Foundation
import XCTest
@testable import EbbDesktop

@MainActor
final class PathDetailStateTests: XCTestCase {
    private func client() throws -> EbbClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [DesktopURLProtocol.self]
        return try EbbClient(baseURL: URL(string: "http://127.0.0.1:47340/api/v1")!, token: "fixture", session: URLSession(configuration: configuration))
    }

    func testLateExplanationCannotReplaceANewerPathWithoutCancellation() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.holdDetail("explain")
        let state = PathDetailState(), client = try client()
        let old = Task { await state.load(client: client, path: "/scan/slow") }
        await DesktopTransport.shared.waitUntilHeld()
        await state.load(client: client, path: "/scan/fresh.bin")
        await DesktopTransport.shared.release()
        await old.value
        XCTAssertEqual(state.phase.details?.item.path, "/scan/fresh.bin")
    }

    func testLateAgeResultCannotEnterTheNextFolder() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.holdDetail("ages")
        let state = PathDetailState(), client = try client()
        await state.load(client: client, path: "/scan/slow")
        let old = Task { await state.loadAges(client: client, path: "/scan/slow") }
        await DesktopTransport.shared.waitUntilHeld()
        await state.load(client: client, path: "/scan/fresh")
        await state.loadAges(client: client, path: "/scan/fresh")
        await DesktopTransport.shared.release()
        await old.value
        guard case .loaded(let ages) = state.ages else { return XCTFail("New folder ages should remain loaded") }
        XCTAssertEqual(ages.path, "/scan/fresh")
    }

    func testProtectionRefreshRetainsOwnedDetailsAndWaitsBeforeEnablingCleanup() async throws {
        await DesktopTransport.shared.reset()
        let state = PathDetailState(), owner = try client()
        await state.load(client: owner, path: "/scan/slow")
        let original = try XCTUnwrap(state.phase.details)
        XCTAssertTrue(state.phase.isCurrent)
        await DesktopTransport.shared.holdDetail("explain")
        let refresh = Task { await state.load(client: owner, path: "/scan/slow") }
        await DesktopTransport.shared.waitUntilHeld()
        XCTAssertEqual(state.phase.details, original)
        XCTAssertFalse(state.phase.isCurrent)
        await DesktopTransport.shared.release()
        await refresh.value
        XCTAssertTrue(state.phase.isCurrent)
    }

    func testSavedIgnoreSupersedesAnOlderReadAndKeepsTheOpenDetails() async throws {
        try await withFinding { state, owner, token, path in
            let finding = try XCTUnwrap(state.phase.details?.findings.first)
            XCTAssertTrue(state.canEdit(finding, client: owner, path: path))
            let gate = await ReviewFixtureTransport.shared.hold(token, endpoint: "explain")
            let previousRead = Task { await state.load(client: owner, path: path) }
            await gate.waitUntilHeld()
            state.applySavedIgnore(true, findingID: finding.id, client: owner, path: path)
            XCTAssertEqual(state.phase.details?.item.path, path)
            XCTAssertEqual(state.phase.details?.findings.first?.ignored, true)
            XCTAssertFalse(state.phase.isCurrent)
            await gate.release()
            await previousRead.value
            XCTAssertEqual(state.phase.details?.findings.first?.ignored, true)
            XCTAssertFalse(state.canEdit(finding, client: owner, path: path))
        }
    }

    func testRefreshFailureRetainsTheSavedFindingAndRetryRestoresEditing() async throws {
        try await withFinding { state, owner, token, path in
            let finding = try XCTUnwrap(state.phase.details?.findings.first)
            state.applySavedIgnore(true, findingID: finding.id, client: owner, path: path)
            await ReviewFixtureTransport.shared.respondWith(token, path: "/explain", status: 503,
                data: Data(#"{"error":"Owned detail refresh failed"}"#.utf8))
            await state.load(client: owner, path: path)
            XCTAssertEqual(state.phase.details?.item.path, path)
            XCTAssertEqual(state.phase.details?.findings.first?.ignored, true)
            XCTAssertTrue(state.phase.refreshError?.contains("Owned detail refresh failed") == true)
            let ignored = finding.settingIgnored(true)
            XCTAssertFalse(state.canEdit(ignored, client: owner, path: path))
            await ReviewFixtureTransport.shared.respondWith(token, path: "/explain", data: try self.explanation(at: path, finding: ignored))
            await state.load(client: owner, path: path)
            XCTAssertTrue(state.canEdit(ignored, client: owner, path: path))
            state.applySavedIgnore(false, findingID: finding.id, client: owner, path: path)
            XCTAssertEqual(state.phase.details?.findings.first?.ignored, false)
            state.cancel()
            state.applySavedIgnore(true, findingID: finding.id, client: owner, path: path)
            XCTAssertEqual(state.phase.details?.findings.first?.ignored, false)
        }
    }

    func testWrongFileResponseCannotReplaceTheCurrentDetails() async throws {
        try await withFinding { state, owner, token, path in
            let before = try XCTUnwrap(state.phase.details)
            let finding = try XCTUnwrap(before.findings.first)
            let transport = ReviewFixtureTransport.shared
            await transport.respondWith(token, path: "/explain", data: try self.explanation(at: "/scan/Other.tmp", finding: finding))
            await state.load(client: owner, path: path)
            XCTAssertFalse(state.phase.isCurrent)
            XCTAssertEqual(state.phase.details, before)
            XCTAssertNotNil(state.phase.refreshError)
            XCTAssertFalse(state.canEdit(finding, client: owner, path: path))
            let freshState = PathDetailState()
            await freshState.load(client: owner, path: path)
            XCTAssertNil(freshState.phase.details)
            await transport.respondWith(token, path: "/explain", data: try self.explanation(at: path, finding: finding))
            await state.load(client: owner, path: path)
            XCTAssertTrue(state.canEdit(finding, client: owner, path: path))
        }
    }

    func testAnAgeResponseForAnotherFolderIsRefused() async throws {
        try await withFinding { state, owner, token, _ in
            let path = "/scan/Archive"
            let folder = FileItem(path: path, name: "Archive", kind: "dir", alloc: 4096, bytes: 4096, files: 3, modified: 0)
            let transport = ReviewFixtureTransport.shared
            let item = try JSONSerialization.jsonObject(with: JSONEncoder().encode(folder))
            await transport.respondWith(token, path: "/explain", data: try JSONSerialization.data(withJSONObject: ["item": item]))
            await state.load(client: owner, path: path)
            await transport.respondWith(token, path: "/ages", data: Data(#"{"path":"/scan/Other","buckets":[]}"#.utf8))
            await state.loadAges(client: owner, path: path)
            guard case .failed = state.ages else { return XCTFail("Different folder ages cannot be shown") }
            await transport.respondWith(token, path: "/ages", data: Data(#"{"path":"/scan/Archive","buckets":[]}"#.utf8))
            await state.loadAges(client: owner, path: path)
            guard case .loaded(let ages) = state.ages else { return XCTFail("The exact path should recover") }
            XCTAssertEqual(ages.path, path)
        }
    }

    private func withFinding(_ run: (PathDetailState, EbbClient, String, String) async throws -> Void) async throws {
        let token = "path-finding-" + UUID().uuidString
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let owner = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47340/api/v1")!, token: token, session: session)
        let path = "/scan/Archive.tmp"
        let finding = FindingView(id: "archive", ruleId: "archive", title: "Archive scratch", category: "app-cache",
            safety: "regenerable", bytes: 1024, alloc: 1024, why: "Owned fixture", impact: "The app can rebuild it",
            actions: [.init(kind: "delete")])
        let response = try explanation(at: path, finding: finding)
        let transport = ReviewFixtureTransport.shared
        await transport.register(token, reviews: [])
        await transport.respondWith(token, path: "/explain", data: response)
        let state = PathDetailState()
        await state.load(client: owner, path: path)
        do { try await run(state, owner, token, path) }
        catch { await transport.unregister(token); throw error }
        await transport.unregister(token)
    }

    private func explanation(at path: String, finding: FindingView) throws -> Data {
        let encoder = JSONEncoder()
        let file = FileItem(path: path, name: "Archive.tmp", kind: "file", alloc: 1024, bytes: 1024, files: 1, modified: 0)
        let item = try JSONSerialization.jsonObject(with: encoder.encode(file))
        let entry = try JSONSerialization.jsonObject(with: encoder.encode(finding))
        return try JSONSerialization.data(withJSONObject: ["item": item, "findings": [entry], "biggest": []])
    }

    func testAgeFailureIsVisibleAndRetryDoesNotReloadDetails() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.failAges(true)
        let state = PathDetailState(), client = try client()
        await state.load(client: client, path: "/scan/folder")
        let details = state.phase.details
        await state.loadAges(client: client, path: "/scan/folder")
        guard case .failed(let message) = state.ages else { return XCTFail("Age failure must have a visible state") }
        XCTAssertTrue(message.contains("Fixture age read failed"))
        XCTAssertEqual(state.phase.details, details)
        await DesktopTransport.shared.failAges(false)
        await state.loadAges(client: client, path: "/scan/folder")
        guard case .loaded = state.ages else { return XCTFail("Age-only retry should recover") }
        let explanations = await DesktopTransport.shared.count("explain")
        XCTAssertEqual(explanations, 1)
        XCTAssertEqual(state.phase.details, details)
    }

    func testDisconnectedDetailsDoNotSpinAndReconnectChangesTheRequestIdentity() async throws {
        await DesktopTransport.shared.reset()
        let state = PathDetailState(), first = try client(), second = try client()
        await state.load(client: nil, path: "/scan/folder")
        guard case .unavailable = state.phase else { return XCTFail("A missing connection must not leave a progress indicator") }
        XCTAssertNotEqual(PathDetailRequestID(path: "/scan/folder", client: nil), PathDetailRequestID(path: "/scan/folder", client: first))
        XCTAssertNotEqual(PathDetailRequestID(path: "/scan/folder", client: first), PathDetailRequestID(path: "/scan/folder", client: second))
        await state.load(client: first, path: "/scan/folder")
        XCTAssertEqual(state.phase.details?.item.path, "/scan/folder")
            XCTAssertTrue(state.ownsCurrentDetails(client: first, path: "/scan/folder"))
            XCTAssertFalse(state.ownsCurrentDetails(client: second, path: "/scan/folder"))
    }

    func testClosingInvalidatesAnInFlightDetailResponse() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.holdDetail("explain")
        let state = PathDetailState(), client = try client()
        let old = Task { await state.load(client: client, path: "/scan/slow") }
        await DesktopTransport.shared.waitUntilHeld()
        state.cancel()
        await DesktopTransport.shared.release()
        await old.value
        XCTAssertNil(state.phase.details)
        await state.load(client: client, path: "/scan/reopened.bin")
        XCTAssertEqual(state.phase.details?.item.path, "/scan/reopened.bin")
    }

    func testFileDetailsNeverRequestFolderAges() async throws {
        await DesktopTransport.shared.reset()
        let state = PathDetailState(), client = try client()
        await state.load(client: client, path: "/scan/file.bin")
        await state.loadAges(client: client, path: "/scan/file.bin")
        let ages = await DesktopTransport.shared.count("ages")
        XCTAssertEqual(ages, 0)
        XCTAssertEqual(state.phase.details?.item.kind, "file")
    }

    func testCancellationStopsLoadingAndTheClientRemainsUsable() async throws {
        await DesktopTransport.shared.reset()
        await DesktopTransport.shared.holdDetail("explain")
        let state = PathDetailState(), client = try client()
        let pending = Task { await state.load(client: client, path: "/scan/slow") }
        await DesktopTransport.shared.waitUntilHeld()
        pending.cancel()
        await pending.value
        guard case .idle = state.phase else { return XCTFail("Cancelled reads must leave no error or progress state") }
        await DesktopTransport.shared.release()
        await state.load(client: client, path: "/scan/next.bin")
        XCTAssertEqual(state.phase.details?.item.path, "/scan/next.bin")
    }
}
