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
