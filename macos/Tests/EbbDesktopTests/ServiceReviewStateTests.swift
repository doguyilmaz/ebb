import EbbCore
import EbbRuntime
import Foundation
import Testing
@testable import EbbDesktop

@MainActor
struct ServiceReviewStateTests {
    private func result(_ action: ServiceAction = .restart) -> ServiceReview { .init(action: action.rawValue, available: true, message: "Fixture setup checked", currentVersion: "0.8.22", candidateVersion: "0.8.23", token: String(repeating: "a", count: 64)) }
    private func client(_ token: String) throws -> EbbClient { try EbbClient(baseURL: #require(URL(string: "http://127.0.0.1:47439/api/v1")), token: token) }

    @Test func onlyTheCurrentCompletedReviewCanBeConfirmedOnce() async throws {
        var inspected: [ServiceAction] = []
        let state = ServiceReviewState { action in inspected.append(action); return result(action) }
        let client = try client("current")
        state.open(.restart, client: client); let request = try #require(state.request)
        #expect(inspected.isEmpty && state.confirmation(request.id, client: client) == nil)
        await state.check(request)
        #expect(inspected == [.restart])
        #expect(state.confirmation(request.id, client: client) == result())
        #expect(state.request == nil && state.confirmation(request.id, client: client) == nil)
    }
    @Test func aLateReviewAndOldDismissalCannotReplaceOrCloseTheNewRequest() async throws {
        let gate = ReviewResponseGate(endpoint: "restart")
        let state = ServiceReviewState { action in await gate.pause(action.rawValue); return result(action) }
        state.open(.restart, client: nil); let old = try #require(state.request)
        let task = Task { await state.check(old) }; await gate.waitUntilHeld()
        state.open(.uninstall, client: nil); let current = try #require(state.request); await state.check(current)
        await gate.release(); await task.value; state.close(id: old.id)
        #expect(state.request?.id == current.id && state.phase == .result(result(.uninstall)))
        #expect(state.confirmation(current.id, client: nil)?.action == "uninstall")
    }
    @Test func changedConnectionsRequireAnotherReviewBeforeConfirmation() async throws {
        let state = ServiceReviewState { _ in result() }
        let old = try client("old"), replacement = try client("new")
        state.open(.restart, client: old); let request = try #require(state.request); await state.check(request)
        #expect(!state.matches(replacement) && state.confirmation(request.id, client: replacement) == nil)
        guard case .failed = state.phase else { Issue.record("changed connection did not invalidate confirmation"); return }
        #expect(state.request?.id == request.id)
    }
    @Test func disconnectedRecoveryCanBeReviewedButCannotFollowANewConnection() async throws {
        let state = ServiceReviewState { action in result(action) }
        state.open(.recover, client: nil); let first = try #require(state.request); await state.check(first)
        #expect(state.confirmation(first.id, client: nil)?.action == "recover")
        state.open(.recover, client: nil); let second = try #require(state.request); await state.check(second)
        #expect(state.confirmation(second.id, client: try client("appeared")) == nil)
    }
    @Test func blockedAndMalformedReviewsNeverOfferConfirmation() async throws {
        for review in [ServiceReview(action: "restart", available: false, reason: "older-service", message: "Older service needs to stop"), ServiceReview(action: "restart", available: true, message: "No fingerprint"), result(.uninstall)] {
            let state = ServiceReviewState { _ in review }
            state.open(.restart, client: nil); let request = try #require(state.request); await state.check(request)
            #expect(state.confirmation(request.id, client: nil) == nil)
        }
    }
    @Test func closingCancelsPendingInspectionAndDoesNotRetainAClient() async throws {
        let gate = ReviewResponseGate(endpoint: "restart")
        let state = ServiceReviewState { action in await gate.pause(action.rawValue); try Task.checkCancellation(); return result(action) }
        var client: EbbClient? = try client("released"); weak var released = client
        state.open(.restart, client: client); let request = try #require(state.request)
        let task = Task { await state.check(request) }; await gate.waitUntilHeld(); state.close(id: request.id)
        client = nil; #expect(released == nil)
        await gate.release(); await task.value
        #expect(state.request == nil && state.phase == .checking)
    }
    @Test func recheckingKeepsTheSheetIdentityAndRetiresAnOlderInspection() async throws {
        let gate = ReviewResponseGate(endpoint: "first")
        var calls = 0
        let state = ServiceReviewState { action in
            calls += 1; let number = calls
            if number == 1 { await gate.pause("first") }
            return ServiceReview(action: action.rawValue, available: true, message: "Checked", currentVersion: "0.8.22", candidateVersion: "0.8.\(22+number)", token: String(repeating: "a", count: 64))
        }
        state.open(.restart, client: nil); let initial = try #require(state.request)
        let task = Task { await state.check(initial) }; await gate.waitUntilHeld()
        state.recheck(client: nil); let current = try #require(state.request)
        #expect(current.id == initial.id && state.attempt == 1)
        await state.check(current); await gate.release(); await task.value
        #expect(state.confirmation(current.id, client: nil)?.candidateVersion == "0.8.24")
    }
}
