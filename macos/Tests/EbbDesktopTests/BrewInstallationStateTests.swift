import EbbRuntime
import Testing
@testable import EbbDesktop
@testable import EbbRuntime

@MainActor
struct BrewInstallationStateTests {
    @Test func changingInstallationClearsTheOldListAndInspectionBeforeTheNewReadCompletes() async throws {
        let arm = try BrewFixture.inventory()
        let intel = try BrewFixture.inventory(count: 1, firstVersions: ["1.2.0"], installation: .intel)
        let gate = ReviewResponseGate(endpoint: "intel")
        var chosen = BrewInstallation.appleSilicon
        let state = BrewState(read: {
            guard chosen == .intel else { return arm }
            await gate.pause("intel")
            return intel
        }, prepare: { BrewReview(executable: chosen.executable, package: $0) }, performWithProgress: { _, _ in arm },
           discover: { BrewInstallation.allCases }, choose: { chosen = $0 })
        await state.read()
        state.selectedID = state.listing.last?.id
        state.position = 72
        let originalListContext = state.listContext

        await state.prepare(nil)
        await state.switchInstallation(.intel)
        #expect(chosen == .appleSilicon && state.review?.executable == arm.executable)
        state.cancelReview()

        let read = Task { await state.switchInstallation(.intel) }
        await gate.waitUntilHeld()
        #expect(state.selectedInstallation == .intel && state.inventory == nil)
        #expect(state.selected == nil && state.listing.isEmpty && state.position == 0)
        #expect(state.listContext != originalListContext)
        await state.switchInstallation(.appleSilicon)
        #expect(chosen == .intel)
        await gate.release()
        await read.value
        #expect(state.inventory == intel && state.selected == state.listing.first)
        #expect(state.listing.first { $0.kind == .formula }?.installed == ["1.2.0"])
        #expect(state.listing.count == intel.updates.count)
    }

    @Test func failedReadAfterSwitchCannotShowTheFormerInstallation() async throws {
        let arm = try BrewFixture.inventory()
        let intel = try BrewFixture.inventory(installation: .intel)
        var chosen = BrewInstallation.appleSilicon
        let readFailure = ReadFailure()
        let state = BrewState(read: {
            guard chosen == .intel else { return arm }
            if readFailure.enabled { throw BrewError.unavailable }
            return intel
        }, prepare: { BrewReview(executable: chosen.executable, package: $0) }, performWithProgress: { _, _ in arm },
           discover: { BrewInstallation.allCases }, choose: { chosen = $0 })
        await state.read()
        await state.switchInstallation(.intel)
        #expect(state.selectedInstallation == .intel && state.inventory == nil && state.listing.isEmpty)
        #expect(state.error != nil && !state.noticeDetail.contains("Previous results"))
        readFailure.enabled = false
        await state.read()
        #expect(state.inventory == intel && state.error == nil)
    }

    private final class ReadFailure {
        var enabled = true
    }
}
