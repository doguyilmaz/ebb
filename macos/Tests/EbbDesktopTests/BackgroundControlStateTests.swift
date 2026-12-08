import EbbRuntime
import Foundation
import Testing
@testable import EbbDesktop
@testable import EbbRuntime

@MainActor
struct BackgroundControlStateTests {
    @Test func selectingAnotherSpellingRetiresThePreviousCheckAndReview() async throws {
        func helper(_ name: String) -> BackgroundItem {
            BackgroundItem(path: "/owned/\(name).plist", label: "org.example.helper",
                           executable: "/owned/program", scope: .userAgents, status: .targetFound)
        }
        let first = helper("Café"), second = helper("Cafe\u{301}")
        let inventory = BackgroundInventorySnapshot(items: [first, second], unreadableSources: [], limited: false, checkedAt: Date())
        let state = BackgroundWorkspaceFixture.state(inventory)
        await state.load()
        await state.check(first)
        await state.prepare(.pause, for: first)
        let earlier = try #require(state.review)
        state.selectedID = second.id
        #expect(state.selected?.path.utf8.elementsEqual(second.path.utf8) == true)
        #expect(state.checked == nil && state.review == nil)
        await state.perform(earlier)
        await state.check(first)
        #expect(state.checked == nil)
        await state.check(second)
        await state.prepare(.pause, for: second)
        #expect(state.review?.item.path.utf8.elementsEqual(second.path.utf8) == true)
    }

    @Test func aConflictingConfigurationStaysWithItsSelectedHelper() async throws {
        let inventory = BackgroundWorkspaceFixture.inventory()
        let path = "/Library/LaunchAgents/other-config.plist"
        let state = BackgroundItemsState(read: { inventory }, check: { item in
            if item.id == inventory.items.first?.id { throw BackgroundControlError.duplicateLabel(path) }
            return BackgroundWorkspaceFixture.launch()
        }, prepare: { BackgroundWorkspaceFixture.review($0, $1) }, perform: { _ in BackgroundWorkspaceFixture.launch() })
        await state.load()
        let item = try #require(state.selected)
        await state.check(item)
        #expect(state.conflictingConfiguration == path && state.checked == nil)
        await state.prepare(.pause, for: item)
        #expect(state.review == nil)
        state.selectedID = inventory.items[1].id
        #expect(state.conflictingConfiguration == nil)
        await state.check(inventory.items[1])
        #expect(state.conflictingConfiguration == nil && state.checked != nil)
    }

    @Test func changingSelectionCancelsAndDrainsAStatusReadBeforeAnotherRequest() async throws {
        let inventory = BackgroundWorkspaceFixture.inventory(), gate = ReviewResponseGate(endpoint: "check")
        let state = BackgroundItemsState(read: { inventory }, check: { _ in await gate.pause("check"); return BackgroundWorkspaceFixture.launch() }, prepare: { BackgroundWorkspaceFixture.review($0, $1) }, perform: { _ in BackgroundWorkspaceFixture.launch() })
        await state.load(); let first = try #require(state.selected)
        let task = Task { await state.check(first) }; await gate.waitUntilHeld()
        state.selectedID = inventory.items[1].id
        #expect(state.isRunning && state.work == .stopping && state.checked == nil)
        await state.check(inventory.items[1]); #expect(state.work == .stopping)
        await gate.release(); await task.value
        #expect(!state.isRunning && state.checked == nil && state.review == nil)
    }
    @Test func mutationKeepsTheWorkspaceInterlockAndCanFinishWhileBrowsing() async throws {
        let inventory = BackgroundWorkspaceFixture.inventory(), gate = ReviewResponseGate(endpoint: "perform")
        let state = BackgroundItemsState(read: { inventory }, check: { _ in BackgroundWorkspaceFixture.launch() }, prepare: { BackgroundWorkspaceFixture.review($0, $1) }, perform: { _ in await gate.pause("perform"); return BackgroundWorkspaceFixture.launch(loaded: false, allowed: false) })
        let store = EbbStore(backgroundItemsState: state); store.section = .background
        await state.load(); let item = try #require(state.selected); await state.check(item); await state.prepare(.pause, for: item)
        let review = try #require(state.review), task = Task { await state.perform(review) }; await gate.waitUntilHeld()
        store.section = .overview
        #expect(state.isRunning && store.working && !store.canReconnect)
        let revision = state.revision; state.requestRefresh()
        #expect(state.revision == revision, "Keyboard refresh can’t retire an active helper request")
        await gate.release(); await task.value
        #expect(!state.isRunning && state.checked?.startupAllowed == false && state.notice.contains("paused"))
        await store.stop()
    }
    @Test func failedChangesRetainInventoryAndRequireAFreshCheck() async throws {
        let inventory = BackgroundWorkspaceFixture.inventory()
        let state = BackgroundItemsState(read: { inventory }, check: { _ in BackgroundWorkspaceFixture.launch() }, prepare: { BackgroundWorkspaceFixture.review($0, $1) }, perform: { _ in throw BackgroundControlError.partialChange("owned fixture step") })
        await state.load(); let item = try #require(state.selected); await state.check(item); await state.prepare(.pause, for: item)
        let review = try #require(state.review); await state.perform(review)
        #expect(state.snapshot?.items == inventory.items && state.checked == nil && state.error?.contains("startup setting") == true && !state.isRunning)
        await state.prepare(.pause, for: item); #expect(state.review == nil)
    }
    @Test func shutdownRetiresALateInventoryWithoutDiscardingItsReadFilters() async throws {
        let inventory = BackgroundWorkspaceFixture.inventory(), gate = ReviewResponseGate(endpoint: "inventory")
        let state = BackgroundItemsState(read: { await gate.pause("inventory"); return inventory }, check: { _ in BackgroundWorkspaceFixture.launch() }, prepare: { BackgroundWorkspaceFixture.review($0, $1) }, perform: { _ in BackgroundWorkspaceFixture.launch() })
        state.query = "Studio"; let task = Task { await state.load() }; await gate.waitUntilHeld()
        await state.stop(); await gate.release(); await task.value
        #expect(state.snapshot == nil && !state.loading && state.query == "Studio")
    }
    @Test func aRetainedRequestDoesNotRetainAClosedState() async throws {
        let inventory = BackgroundWorkspaceFixture.inventory(), gate = ReviewResponseGate(endpoint: "check")
        var state: BackgroundItemsState? = BackgroundItemsState(read: { inventory }, check: { _ in await gate.pause("check"); return BackgroundWorkspaceFixture.launch() }, prepare: { BackgroundWorkspaceFixture.review($0, $1) }, perform: { _ in BackgroundWorkspaceFixture.launch() })
        await state?.load(); let item = try #require(state?.selected)
        // The caller's task owns its await until it settles; the state's owned
        // operation has no independent strong reference back to the state.
        weak var released = state
        let checking = Task { [weak state] in await state?.check(item) }
        await gate.waitUntilHeld(); state?.requestStop(); await gate.release(); await checking.value
        state = nil; #expect(released == nil)
    }
}
