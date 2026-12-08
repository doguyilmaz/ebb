import AppKit
import Combine
import EbbCore
import SwiftUI
import Testing
@testable import EbbDesktop

@MainActor
struct HistoryConnectionTests {
    @Test func changingOnlyTheClientRestartsTheMountedComparison() async throws {
        let oldToken = "history-old-" + UUID().uuidString, newToken = "history-new-" + UUID().uuidString
        let result = HistoryWorkspaceFixture.diff(count: 2)
        await ReviewFixtureTransport.shared.register(oldToken, reviews: [], historyDiff: result)
        await ReviewFixtureTransport.shared.register(newToken, reviews: [], historyDiff: result)
        let configuration = URLSessionConfiguration.ephemeral; configuration.protocolClasses = [ReviewURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let url = try #require(URL(string: "http://127.0.0.1:47439/api/v1"))
        let oldClient = try EbbClient(baseURL: url, token: oldToken, session: session)
        let newClient = try EbbClient(baseURL: url, token: newToken, session: session)
        let oldGate = await ReviewFixtureTransport.shared.hold(oldToken, endpoint: "diff")
        let newGate = await ReviewFixtureTransport.shared.hold(newToken, endpoint: "diff")
        let store = HistoryWorkspaceFixture.store(variant: "normal"); store.connection = .ready(oldClient)
        let (host, window) = AppLibraryFixture.mount(HistoryView(store: store))
        defer { window.contentView = nil }
        await oldGate.waitUntilHeld()
        store.connection = .ready(newClient); host.layoutSubtreeIfNeeded()
        await newGate.waitUntilHeld()
        var observation: AnyCancellable?
        let received: DiffResponse = await withCheckedContinuation { continuation in
            observation = store.historyState.$diff.compactMap { $0 }.first().sink { continuation.resume(returning: $0) }
            Task { await oldGate.release(); await newGate.release() }
        }
        withExtendedLifetime(observation) {}
        #expect(received == result)
        #expect(await ReviewFixtureTransport.shared.reads(newToken) == ["diff"])
        await ReviewFixtureTransport.shared.unregister(oldToken); await ReviewFixtureTransport.shared.unregister(newToken)
    }
}
