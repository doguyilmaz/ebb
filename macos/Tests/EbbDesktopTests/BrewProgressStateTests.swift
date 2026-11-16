import EbbRuntime
import Testing
@testable import EbbDesktop
@testable import EbbRuntime

@MainActor
struct BrewProgressStateTests {
    @Test func phaseFeedbackAndUnreadCompletionSurviveNavigationWithoutDiscardingInventory() async throws {
        let inventory = try BrewFixture.inventory()
        let gates = (0..<3).map { _ in ReviewResponseGate(endpoint: "phase") }
        let state = BrewState(read: { inventory }, prepare: { BrewReview(executable: inventory.executable, package: $0) }, performWithProgress: { _, progress in
            for (index, phase) in [BrewExecutionPhase.validating, .applying, .checkingInventory].enumerated() {
                await progress(phase); await gates[index].pause("phase")
            }
            return inventory
        })
        let store = BrewFixture.store(state)
        await state.read(); await state.prepare(nil); let review = try #require(state.review)
        let work = Task { await state.perform(review) }
        for (index, phase) in [BrewExecutionPhase.validating, .applying, .checkingInventory].enumerated() {
            await gates[index].waitUntilHeld()
            #expect(state.phase == phase && state.isRunning && store.working)
            #expect(state.inventory == inventory && !state.hasUnreadResult)
            if phase == .checkingInventory { #expect(state.statusTitle.contains("finished") && state.statusDetail.contains("previous inventory")) }
            store.section = .apps; store.section = .homebrew
            #expect(state.phase == phase && state.isRunning)
            await gates[index].release()
        }
        store.section = .apps; await work.value
        #expect(!state.isRunning && state.phase == nil && state.hasUnreadResult)
        #expect(state.notice.contains("refreshed") && state.noticeDetail.contains("Inventory checked"))
        state.acknowledgeResult(); #expect(!state.hasUnreadResult)
    }
    @Test func stopKeepsItsFeedbackWhenLatePhaseArrivesAndKeepsCompletedCommandMeaning() async throws {
        let inventory = try BrewFixture.inventory()
        for checking in [false, true] {
            let gate = ReviewResponseGate(endpoint: "work")
            let state = BrewState(read: { inventory }, prepare: { BrewReview(executable: inventory.executable, package: $0) }, performWithProgress: { _, progress in
                await progress(checking ? .checkingInventory : .applying)
                await gate.pause("work")
                await progress(.checkingInventory)
                return inventory
            })
            await state.prepare(nil); let review = try #require(state.review)
            let work = Task { await state.perform(review) }; await gate.waitUntilHeld()
            state.requestStop(); #expect(state.statusTitle == "Stopping Homebrew…")
            await gate.release(); await work.value
            #expect(state.inventory == nil && state.hasUnreadResult && state.phase == nil)
            #expect(checking ? state.notice == "Homebrew finished · inventory check stopped" : state.notice.contains("changes already made may remain"))
        }
    }
    @Test func followUpFailureHasImmediateActionableFeedbackAndKeepsEarlierInventory() async throws {
        let inventory = try BrewFixture.inventory()
        for error in [BrewError.followUpFailed("Owned read failure"), .outcomeUnconfirmed] {
            let state = BrewState(read: { inventory }, prepare: { BrewReview(executable: inventory.executable, package: $0) }, perform: { _ in throw error })
            await state.read(); await state.prepare(nil); let review = try #require(state.review)
            await state.perform(review)
            #expect(state.notice.hasPrefix("Homebrew finished") && state.noticeDetail.contains("Read inventory again"))
            #expect(state.inventory == inventory && state.error != nil && state.hasUnreadResult)
            await state.read()
            #expect(state.error == nil && !state.hasUnreadResult && state.noticeDetail.contains("Inventory checked"))
        }
    }
}
