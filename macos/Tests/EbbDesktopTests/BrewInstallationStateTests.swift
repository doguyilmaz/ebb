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
        #expect(state.workInstallation == .intel)
        #expect(state.selected == nil && state.listing.isEmpty && state.position == 0)
        #expect(state.listContext != originalListContext)
        await state.switchInstallation(.appleSilicon)
        #expect(chosen == .intel)
        await gate.release()
        await read.value
        #expect(state.workInstallation == nil)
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

    @Test func eachInstallationRetainsItsOwnPackageVerificationUntilItsInventoryCanBeRead() async throws {
        let arm = try BrewFixture.inventory(count: 2)
        let armUpdated = try BrewFixture.inventory(count: 2, firstVersions: ["2.0.0"])
        let intel = try BrewFixture.inventory(count: 2, firstVersions: ["1.4.0"], installation: .intel)
        let intelUpdated = try BrewFixture.inventory(count: 2, firstVersions: ["2.0.0"], installation: .intel)
        let packageID = try #require(arm.packages.first { $0.kind == .formula && $0.canUpgrade }).id
        var chosen = BrewInstallation.appleSilicon
        var commands: [String] = []
        let armReadFailure = ReadFailure()
        armReadFailure.enabled = false
        let state = BrewState(read: {
            if chosen == .intel { return commands.contains(intel.executable) ? intelUpdated : intel }
            if armReadFailure.enabled { throw BrewError.invalidInventory }
            return commands.contains(arm.executable) ? armUpdated : arm
        }, prepare: { BrewReview(executable: chosen.executable, package: $0) }, performWithProgress: { review, progress in
            commands.append(review.executable)
            await progress(.checkingInventory)
            throw BrewError.followUpFailed("The fixture interrupted the inventory check.")
        }, discover: { BrewInstallation.allCases }, choose: { chosen = $0 })

        await state.read()
        await state.prepare(try #require(state.installedPackage(packageID)))
        await state.perform(try #require(state.review))
        #expect(state.needsResultVerification)
        #expect(state.lastPackageChange?.needsAttention == true)
        #expect(state.lastPackageChange?.installation == .appleSilicon)

        await state.switchInstallation(.intel)
        #expect(state.inventory == intel && !state.inventoryNeedsRefresh)
        #expect(state.resultConfirmed == nil && state.operationPackage == nil && !state.hasUnreadResult)
        #expect(state.needsResultVerification(in: .appleSilicon))
        #expect(state.lastPackageChange == nil)
        await state.prepare(try #require(state.installedPackage(packageID)))
        await state.perform(try #require(state.review))
        #expect(state.needsResultVerification)

        armReadFailure.enabled = true
        await state.switchInstallation(.appleSilicon)
        #expect(state.inventory == nil && state.needsResultVerification)
        #expect(state.resultConfirmed == nil && state.operationPackage?.id == packageID)
        #expect(state.packageResultHeading == "Result needs verification")
        await state.prepare(nil)
        #expect(state.review == nil)

        await state.switchInstallation(.intel)
        #expect(state.inventory == intelUpdated && state.resultConfirmed == true)
        #expect(state.upgradeResult == .confirmed(previous: "1.4.0", installed: "2.0.0"))
        #expect(state.selected?.id == packageID && state.selectedOutsideResults)
        let intelResult = try #require(state.lastPackageChange)
        #expect(intelResult.installation == .intel && !intelResult.needsAttention)

        armReadFailure.enabled = false
        await state.switchInstallation(.appleSilicon)
        #expect(state.inventory == armUpdated && state.resultConfirmed == true)
        #expect(state.upgradeResult == .confirmed(previous: "1.0.0", installed: "2.0.0"))
        #expect(state.selected?.id == packageID && state.selectedOutsideResults)
        let armResult = try #require(state.lastPackageChange)
        #expect(armResult.installation == .appleSilicon && !armResult.needsAttention)
        #expect(armResult.id != intelResult.id)
        #expect(state.installations.allSatisfy { !state.needsResultVerification(in: $0) })
        #expect(commands == [arm.executable, intel.executable])
    }

    @Test func aReadOrCancelledReviewKeepsTheLastChangeInItsOriginalInstallation() async throws {
        let arm = try BrewFixture.inventory(count: 4)
        let after = try BrewFixture.inventory(count: 4, firstVersions: ["2.0.0"])
        let intel = try BrewFixture.inventory(count: 4, firstVersions: ["1.4.0"], installation: .intel)
        let package = try #require(arm.packages.first { $0.canUpgrade && $0.kind == .formula })
        var selected = BrewInstallation.appleSilicon
        var updated = false, commands = 0
        let state = BrewState(read: { selected == .intel ? intel : updated ? after : arm },
            prepare: { BrewReview(executable: selected.executable, package: $0) },
            performWithProgress: { _, progress in
                commands += 1
                await progress(.applying)
                await progress(.checkingInventory)
                updated = true
                return after
            }, discover: { BrewInstallation.allCases }, choose: { selected = $0 })
        await state.read()
        await state.prepare(package)
        await state.perform(try #require(state.review))
        let recorded = try #require(state.lastPackageChange)
        #expect(recorded.installation == .appleSilicon && recorded.package.id == package.id)
        #expect(recorded.title == "\(package.name) updated" && !recorded.needsAttention)

        await state.read()
        #expect(state.lastPackageChange == recorded && state.operationPackage == nil)
        #expect(state.notice.contains("Installed versions read"))
        await state.prepare(nil)
        state.cancelReview()
        #expect(state.lastPackageChange == recorded)
        state.showLastPackageChange(recorded)
        #expect(state.selected?.id == package.id && state.selected?.installed == ["2.0.0"])
        #expect(state.selectedOutsideResults)

        await state.switchInstallation(.intel)
        #expect(state.lastPackageChange == nil)
        state.selectedID = state.listing.last?.id
        let selectedIntelID = state.selectedID
        #expect(selectedIntelID != package.id)
        state.showLastPackageChange(recorded)
        #expect(state.selectedID == selectedIntelID)

        await state.switchInstallation(.appleSilicon)
        #expect(state.lastPackageChange == recorded)
        #expect(commands == 1)
    }

    @Test func packageResultsRemainDistinctAcrossChangesReadsAndInstallations() async throws {
        let arm = try BrewFixture.inventory(count: 12)
        let updated = try BrewFixture.inventory(count: 12, firstVersions: ["2.0.0"])
        let intel = try BrewFixture.inventory(count: 12, firstVersions: ["1.4.0"], installation: .intel)
        let gate = ReviewResponseGate(endpoint: "applying")
        let first = try #require(arm.packages.first { $0.token == "studio/tools/tool-0" })
        let second = try #require(arm.packages.first { $0.token == "studio/tools/tool-9" })
        var selected = BrewInstallation.appleSilicon
        var performed = false
        let state = BrewState(read: { selected == .intel ? intel : performed ? updated : arm },
            prepare: { BrewReview(executable: selected.executable, package: $0) },
            performWithProgress: { review, progress in
                if review.package?.id == first.id {
                    await progress(.applying)
                    await gate.pause("applying")
                    performed = true
                }
                return updated
            }, discover: { BrewInstallation.allCases }, choose: { selected = $0 })
        await state.read()
        await state.prepare(first)
        let review = try #require(state.review)
        let operation = Task { await state.perform(review) }
        await gate.waitUntilHeld()
        #expect(state.workInstallation == .appleSilicon)
        #expect(state.recentChange(for: first.id) == nil)
        await gate.release()
        await operation.value
        let firstResult = try #require(state.recentChange(for: first.id))
        #expect(firstResult.heading == "Updated" && !firstResult.needsAttention)

        await state.prepare(second)
        await state.perform(try #require(state.review))
        let secondResult = try #require(state.recentChange(for: second.id))
        #expect(secondResult.needsAttention)
        #expect(state.lastPackageChange == secondResult)
        await state.read()
        #expect(state.operationPackage == nil && state.workInstallation == nil)
        #expect(state.recentChange(for: first.id) == firstResult)
        #expect(state.recentChange(for: second.id) == secondResult)

        await state.switchInstallation(.intel)
        #expect(state.installedPackage(first.id)?.installed == ["1.4.0"])
        #expect(state.recentChange(for: first.id) == nil && state.recentChange(for: second.id) == nil)
        await state.switchInstallation(.appleSilicon)
        #expect(state.recentChange(for: first.id) == firstResult && state.recentChange(for: second.id) == secondResult)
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
