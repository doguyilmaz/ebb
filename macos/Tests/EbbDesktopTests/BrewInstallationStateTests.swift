import EbbRuntime
import Foundation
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

    @Test func onlyExplicitChoiceIsRestoredBeforeInventoryOrReviewInANewSession() async throws {
        let suite = "ebb.brew-choice." + UUID().uuidString
        let preferences = try #require(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        let arm = try BrewFixture.inventory()
        let intel = try BrewFixture.inventory(installation: .intel)
        var chosen = BrewInstallation.appleSilicon
        var commands: [String] = []
        func makeState(_ defaults: UserDefaults) -> BrewState {
            BrewState(read: {
                commands.append("read " + chosen.rawValue)
                return chosen == .intel ? intel : arm
            }, prepare: {
                commands.append("review " + chosen.rawValue)
                return BrewReview(executable: chosen.executable, package: $0)
            }, performWithProgress: { _, _ in arm }, discover: { BrewInstallation.allCases }, choose: {
                chosen = $0
                commands.append("bind " + $0.rawValue)
            }, preferences: defaults)
        }
        let first = makeState(preferences)
        await first.read()
        #expect(first.selectedInstallation == .appleSilicon)
        #expect(preferences.string(forKey: BrewState.installationPreferenceKey) == nil)
        await first.switchInstallation(.intel)
        #expect(preferences.string(forKey: BrewState.installationPreferenceKey) == BrewInstallation.intel.rawValue)

        let reopened = makeState(try #require(UserDefaults(suiteName: suite)))
        chosen = .appleSilicon
        commands = []
        await reopened.loadInstallations()
        #expect(reopened.selectedInstallation == .intel && reopened.inventory == nil && commands.isEmpty)
        await reopened.prepare(nil)
        #expect(reopened.review?.executable == intel.executable)
        #expect(commands == ["bind /usr/local", "review /usr/local"])
        reopened.cancelReview()
        await reopened.read()
        #expect(reopened.inventory == intel && commands.last == "read /usr/local")
    }

    @Test func absentPreferenceDoesNotFallBackToOtherInstallation() async throws {
        let suite = "ebb.brew-choice." + UUID().uuidString
        let preferences = try #require(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        preferences.set(BrewInstallation.intel.rawValue, forKey: BrewState.installationPreferenceKey)
        let inventory = try BrewFixture.inventory()
        var reads = 0, reviews = 0
        let state = BrewState(read: { reads += 1; return inventory }, prepare: {
            reviews += 1
            return BrewReview(executable: inventory.executable, package: $0)
        }, performWithProgress: { _, _ in inventory }, discover: { [.appleSilicon] }, choose: {
            if $0 == .intel { throw BrewError.installationUnavailable($0) }
        }, preferences: preferences)

        await state.read()
        #expect(state.inventory == nil && state.selectedInstallation == .intel && reads == 0)
        #expect(state.notice == "/usr/local is unavailable" && state.noticeDetail.contains("Choose another installation"))
        await state.prepare(nil)
        #expect(state.review == nil && reviews == 0)
        #expect(preferences.string(forKey: BrewState.installationPreferenceKey) == "/usr/local")
        await state.switchInstallation(.appleSilicon)
        #expect(state.inventory == inventory && state.error == nil && reads == 1)
        #expect(preferences.string(forKey: BrewState.installationPreferenceKey) == "/opt/homebrew")
    }

    @Test func mismatchedInventoryAndReviewDoNotReplaceTheRestoredTarget() async throws {
        let suite = "ebb.brew-choice." + UUID().uuidString
        let preferences = try #require(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        preferences.set(BrewInstallation.intel.rawValue, forKey: BrewState.installationPreferenceKey)
        let arm = try BrewFixture.inventory()
        let state = BrewState(read: { arm }, prepare: { BrewReview(executable: arm.executable, package: $0) },
                              performWithProgress: { _, _ in arm }, discover: { BrewInstallation.allCases }, choose: { _ in },
                              preferences: preferences)
        await state.read()
        #expect(state.inventory == nil && state.selectedInstallation == .intel && state.error != nil)
        await state.prepare(nil)
        #expect(state.review == nil && state.selectedInstallation == .intel && state.error != nil)
    }

    private final class ReadFailure {
        var enabled = true
    }
}
