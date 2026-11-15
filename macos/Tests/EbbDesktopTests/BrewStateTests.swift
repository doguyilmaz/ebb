import EbbRuntime
import Foundation
import Testing
@testable import EbbDesktop
@testable import EbbRuntime

@MainActor
struct BrewStateTests {
    @Test func searchFiltersAndSelectionKeepAllInstalledPackagesReachable() async throws {
        let inventory = try BrewFixture.inventory(count: 2000), state = BrewFixture.state(try BrewFixture.inventory(count: 2000))
        await state.read(); #expect(state.listing.count == inventory.updates.count)
        state.filter = .all; #expect(state.listing.count == 2002)
        state.query = "  tool-1999  "; #expect(state.listing.count == 1 && state.selected?.token == "studio/tools/tool-1999")
        state.query = ""; state.filter = .casks; #expect(state.listing.count == 2)
        state.filter = .formulae; #expect(state.listing.count == 2000)
        state.selectedID = state.listing[25].id; let selected = state.selectedID; state.position = 200
        await state.read(); #expect(state.selectedID == selected && state.position == 200)
    }
    @Test func cancelledLateInventoryCannotPublishAndOwnerStaysBusyUntilItSettles() async throws {
        let inventory = try BrewFixture.inventory(), gate = ReviewResponseGate(endpoint: "read")
        let state = BrewState(read: { await gate.pause("read"); return inventory }, prepare: { BrewReview(executable: inventory.executable, package: $0) }, perform: { _ in inventory })
        let store = BrewFixture.store(state), work = Task { await state.read() }; await gate.waitUntilHeld()
        #expect(state.isRunning && store.working && !store.canReconnect)
        state.requestStop(); #expect(state.work == .stopping && state.isRunning)
        await state.read(); #expect(state.work == .stopping)
        await gate.release(); await work.value
        #expect(state.inventory == nil && !state.isRunning && !store.working && store.canReconnect && state.notice.contains("Stopped"))
        await state.read(); #expect(state.inventory != nil)
    }
    @Test func leavingPageAndShutdownRetireLateReviewPreparation() async throws {
        let inventory = try BrewFixture.inventory(), gate = ReviewResponseGate(endpoint: "review")
        let state = BrewState(read: { inventory }, prepare: { package in await gate.pause("review"); return BrewReview(executable: inventory.executable, package: package) }, perform: { _ in inventory })
        let store = BrewFixture.store(state), work = Task { await state.prepare(nil) }; await gate.waitUntilHeld()
        store.section = .overview; let stopping = Task { await state.stop() }; await gate.release(); await work.value; await stopping.value
        #expect(state.review == nil)
        await state.prepare(nil); #expect(state.review != nil)
    }
    @Test func heldFailureKeepsTheReadableInventoryAndHasBoundedDetails() async throws {
        let inventory = try BrewFixture.inventory()
        let state = BrewState(read: { inventory }, prepare: { BrewReview(executable: inventory.executable, package: $0) }, perform: { _ in throw BrewError.commandFailed(7, String(repeating: "Owned error. ", count: 1000)) })
        await state.read(); await state.prepare(nil); let review = try #require(state.review)
        await state.perform(review)
        #expect(state.inventory == inventory && state.error?.contains("code 7") == true && state.review == nil && !state.isRunning)
        await state.perform(review); #expect(state.review == nil)
    }
    @Test func browseElsewhereDoesNotCancelAnExplicitlyStartedOperation() async throws {
        let inventory = try BrewFixture.inventory(), gate = ReviewResponseGate(endpoint: "perform")
        let state = BrewState(read: { inventory }, prepare: { BrewReview(executable: inventory.executable, package: $0) }, perform: { _ in await gate.pause("perform"); return inventory })
        let store = BrewFixture.store(state); await state.prepare(nil); let review = try #require(state.review)
        let work = Task { await state.perform(review) }; await gate.waitUntilHeld(); store.section = .apps
        #expect(state.isRunning && store.working)
        await gate.release(); await work.value; #expect(!state.isRunning && state.inventory == inventory)
    }
    @Test func finishedRequestsAndStoreForwardingDoNotRetainTheState() async throws {
        let inventory = try BrewFixture.inventory()
        var state: BrewState? = BrewFixture.state(inventory)
        weak var retained = state
        var store: EbbStore? = BrewFixture.store(try #require(state))
        await state?.read(); await state?.prepare(nil)
        let review = try #require(state?.review); await state?.perform(review)
        store = nil; state = nil; #expect(retained == nil)
        _ = store
    }
    @Test func reviewPreparationOwnsBusyStateAndNavigationCancelsItsLateResult() async throws {
        let inventory = try BrewFixture.inventory(), gate = ReviewResponseGate(endpoint: "review")
        let state = BrewState(read: { inventory }, prepare: { package in await gate.pause("review"); return BrewReview(executable: inventory.executable, package: package) }, perform: { _ in inventory })
        let store = BrewFixture.store(state), work = Task { await state.prepare(nil) }; await gate.waitUntilHeld()
        #expect(state.work == .preparing && store.working)
        store.section = .overview; #expect(state.work == .stopping && state.isRunning)
        await gate.release(); await work.value
        #expect(state.review == nil && !state.isRunning && state.notice == "Review cancelled · no package change was started")
    }
    @Test func appLaunchFailuresExplainTheStopWithoutDiscardingTheInventory() async throws {
        let inventory = try BrewFixture.inventory()
        let state = BrewState(read: { inventory }, prepare: { BrewReview(executable: inventory.executable, package: $0) }, perform: { _ in throw BrewError.applicationOpened("Owned Studio") })
        await state.read(); await state.prepare(nil); let review = try #require(state.review); await state.perform(review)
        #expect(state.notice == "Operation stopped · Owned Studio opened" && state.error?.contains("Changes already made") == true)
        #expect(state.inventory == inventory && !state.isRunning)
    }
    @Test func nativeCellCanReuseAnAppIconAfterDisplayingAFormula() throws {
        let data = try JSONSerialization.data(withJSONObject: ["formulae": [], "casks": [["token": "owned-app", "name": ["Owned App"], "installed": "1.0.0", "version": "2.0.0", "artifacts": [["app": ["Owned.app"], "target": "/owned/Owned.app"]]]]])
        let app = try #require(BrewInventory.decode(data, executable: "/owned/brew").packages.first), formula = try #require(BrewFixture.inventory().packages.first { $0.kind == .formula })
        let cell = BrewPackageCell(); cell.configure(app)
        #expect(cell.appIcon.representedPath == "/owned/Owned.app")
        cell.configure(formula); #expect(cell.appIcon.representedPath == nil && !cell.appIcon.isDetached)
        cell.configure(app); #expect(cell.appIcon.representedPath == "/owned/Owned.app" && !cell.appIcon.isHidden)
        cell.appIcon.detach()
    }
}
