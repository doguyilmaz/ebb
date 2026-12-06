import EbbRuntime
import Foundation
import Testing
@testable import EbbDesktop
@testable import EbbRuntime

@MainActor
struct BrewManagementStateTests {
    @Test func freshInventoryVerifiesOnlyTheReviewedPackageManagementState() throws {
        let inventory = try BrewFixture.inventory()
        let package = try #require(inventory.packages.first { $0.canPin })
        let missing = BrewInventory(executable: inventory.executable,
            packages: inventory.packages.filter { $0.id != package.id }, readAt: inventory.readAt, catalogRefreshedAt: nil)
        let cases: [(BrewReviewAction, Bool, Bool)] = [
            (.pin(package), false, false),
            (.unpin(package), true, false),
            (.remove(package, .ready(preview: "Owned preview")), false, true)
        ]
        for (action, present, absent) in cases {
            let review = BrewReview(executable: inventory.executable, action: action)
            let verification = try #require(BrewPendingVerification(review: review, commandFinished: true))
            #expect(verification.check(inventory).confirmed == present)
            #expect(verification.check(missing).confirmed == absent)
        }
    }

    @Test func managementUsesItsOwnedWorkAndReportsTheNamedOutcome() async throws {
        let inventory = try BrewFixture.inventory(), package = try #require(inventory.packages.first { $0.token == "studio/tools/tool-0" && $0.canPin })
        let pinned = try BrewFixture.inventory(firstPinned: true)
        let gate = ReviewResponseGate(endpoint: "perform")
        let state = BrewState(read: { inventory }, prepare: { BrewReview(executable: inventory.executable, package: $0) }, perform: { _ in await gate.pause("perform"); return pinned }, manage: { operation, package in
            #expect(operation == .pin)
            return BrewReview(executable: inventory.executable, action: .pin(package))
        })
        await state.read(); state.position = 210
        await state.prepare(.pin, for: package); let review = try #require(state.review)
        let task = Task { await state.perform(review) }; await gate.waitUntilHeld()
        #expect(state.work == .pinning(package.name) && state.review == nil && state.isRunning)
        await gate.release(); await task.value
        #expect(state.notice == "\(package.name) pinned · Homebrew updates are paused" && state.position == 210)
        #expect(!state.isRunning && state.error == nil)
    }
    @Test func blockedRemovalNeverReachesTheUIExecutor() async throws {
        let inventory = try BrewFixture.inventory(), package = try #require(inventory.packages.first)
        var executions = 0
        let state = BrewState(read: { inventory }, prepare: { BrewReview(executable: inventory.executable, package: $0) }, perform: { _ in executions += 1; return inventory }, manage: { _, package in
            BrewReview(executable: inventory.executable, action: .remove(package, .blocked(dependents: ["owned-client"])))
        })
        await state.prepare(.remove, for: package); let review = try #require(state.review)
        await state.perform(review)
        #expect(executions == 0 && state.review == review && !state.isRunning)
    }
    @Test func cancelledManagementPreparationCannotPublishAfterThePageLeaves() async throws {
        let inventory = try BrewFixture.inventory(), package = try #require(inventory.packages.first), gate = ReviewResponseGate(endpoint: "prepare")
        let state = BrewState(read: { inventory }, prepare: { BrewReview(executable: inventory.executable, package: $0) }, perform: { _ in inventory }, manage: { _, package in
            await gate.pause("prepare"); return BrewReview(executable: inventory.executable, action: .pin(package))
        })
        let store = BrewFixture.store(state), task = Task { await state.prepare(.pin, for: package) }
        await gate.waitUntilHeld(); store.section = .overview
        #expect(state.isRunning && state.work == .stopping)
        await gate.release(); await task.value
        #expect(state.review == nil && !state.isRunning)
    }
}
