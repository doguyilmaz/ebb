import EbbRuntime
import Testing
@testable import EbbDesktop
@testable import EbbRuntime

@MainActor
struct BrewProgressStateTests {
    @Test func stoppingReadsAndReviewPreparationNamesTheWorkBeforeApproval() async throws {
        let inventory = try BrewFixture.inventory()
        let app = try #require(inventory.packages.first)
        for reading in [true, false] {
            let gate = ReviewResponseGate(endpoint: "wait")
            let state = BrewState(read: { await gate.pause("wait"); return inventory }, prepare: { package in
                await gate.pause("wait")
                return BrewReview(executable: inventory.executable, package: package)
            }, perform: { _ in Issue.record("No command was approved"); return inventory })
            let task = Task { if reading { await state.read() } else { await state.prepare(app) } }
            await gate.waitUntilHeld()
            state.requestStop()
            state.requestStop()
            #expect(state.statusTitle == (reading ? "Stopping inventory read…" : "Cancelling review…"))
            #expect(state.statusDetail == (reading ? "Stopping the installed package check." : "The package change hasn’t started."))
            if !reading { #expect(state.packageStatusHeading == "Cancelling review") }
            await gate.release()
            await task.value
            #expect(state.review == nil && !state.inventoryNeedsRefresh && state.workBeforeStop == nil)
        }
    }

    @Test func aCompletedUpdateKeepsThePackageOpenWhenOtherUpdatesRemain() async throws {
        let before = try BrewFixture.inventory(count: 8)
        let after = try BrewFixture.inventory(count: 8, firstVersions: ["2.0.0"])
        let package = try #require(before.packages.first { $0.kind == .formula && $0.canUpgrade })
        let state = BrewState(read: { before }, prepare: { BrewReview(executable: before.executable, package: $0) }, perform: { _ in after })
        await state.read()
        state.selectedID = package.id
        await state.prepare(package)
        await state.perform(try #require(state.review))

        #expect(!state.listing.isEmpty && state.listing.allSatisfy { $0.id != package.id })
        #expect(state.selected?.id == package.id && state.selected?.installed == ["2.0.0"])
        #expect(state.selectedOutsideResults)
        state.revealSelection()
        #expect(state.filter == .all && !state.selectedOutsideResults && state.selected?.id == package.id)
        state.query = "unlikely package match"
        #expect(state.listing.isEmpty && state.selected?.id == package.id)
        state.revealSelection()
        #expect(state.query.isEmpty && state.listing.contains { $0.id == package.id })
    }

    @Test func anInterruptedCommandRequiresAFreshInventoryBeforeAnotherPackageReview() async throws {
        let inventory = try BrewFixture.inventory()
        let package = try #require(inventory.packages.first { $0.canUpgrade })
        var reads = 0
        var prepared = 0
        let state = BrewState(read: {
            reads += 1
            if reads == 2 { throw BrewError.invalidInventory }
            return inventory
        }, prepare: {
            prepared += 1
            return BrewReview(executable: inventory.executable, package: $0)
        }, performWithProgress: { _, progress in
            await progress(.applying)
            throw BrewError.commandFailed(2, "The controlled process stopped before verification.")
        })
        await state.read()
        await state.prepare(package)
        await state.perform(try #require(state.review))
        #expect(state.inventoryNeedsRefresh && state.inventory == inventory)
        #expect(state.noticeDetail == "Changes may remain. Recheck installed packages.")
        #expect(state.packageActivity?.title == "Command failed")
        #expect(state.error?.contains("exited with code 2") == true)
        await state.prepare(package)
        #expect(prepared == 1 && state.review == nil)

        await state.read()
        #expect(state.inventoryNeedsRefresh && state.inventory == inventory)
        await state.prepare(package)
        #expect(prepared == 1 && state.review == nil)

        await state.read()
        #expect(!state.inventoryNeedsRefresh)
        await state.prepare(package)
        #expect(prepared == 2 && state.review?.package == package)
    }

    @Test func upgradeUsesTheReviewedPackageAndFreshlyObservedVersions() async throws {
        let inventory = try BrewFixture.inventory(count: 1, firstVersions: ["0.9.0", "1.0.0"])
        let package = try #require(inventory.packages.first { $0.kind == .formula })
        let similarlyNamedCask = BrewPackage(token: package.token, name: package.name, kind: .cask, installed: ["2.0.0"], available: "2.0.0", outdated: false, pinned: false, disabled: false, selfUpdating: false, summary: "", dependencies: [])
        let missing = BrewInventory(executable: inventory.executable, packages: [similarlyNamedCask], readAt: inventory.readAt, catalogRefreshedAt: nil)
        let cases: [(BrewInventory, BrewUpgradeResult)] = [
            (try BrewFixture.inventory(count: 1, firstVersions: ["1.0.0", "2.0.0"]), .confirmed(previous: "0.9.0, 1.0.0", installed: "2.0.0")),
            (try BrewFixture.inventory(count: 1, firstVersions: ["1.0.0", "0.9.0"]), .unchanged(installed: "1.0.0, 0.9.0")),
            (try BrewFixture.inventory(count: 1, firstVersions: ["2.1.0"]), .different(installed: "2.1.0", reviewed: "2.0.0")),
            (missing, .missing)
        ]
        for (latest, expected) in cases {
            let state = BrewState(read: {
                MainActor.preconditionIsolated()
                return inventory
            }, prepare: {
                MainActor.preconditionIsolated()
                return BrewReview(executable: inventory.executable, package: $0)
            }, perform: { _ in
                MainActor.preconditionIsolated()
                return latest
            })
            await state.read(); await state.prepare(package)
            let review = try #require(state.review)
            await state.perform(review)
            #expect(state.inventory == latest && state.hasUnreadResult && state.error == nil && !state.needsResultVerification)
            #expect(state.upgradeResult == expected && state.notice == expected.title(for: package.name) && state.noticeDetail == expected.detail)
            #expect(state.packageResultHeading == expected.heading(observationOnly: false))
            await state.read()
            #expect(state.upgradeResult == nil && state.packageResultHeading == nil && !state.hasUnreadResult)
        }
    }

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
            state.requestStop()
            #expect(state.statusTitle == (checking ? "Stopping inventory check…" : "Stopping Homebrew…"))
            #expect(state.statusDetail.hasPrefix("The command finished") == checking)
            await gate.release(); await work.value
            #expect(state.inventory == nil && state.hasUnreadResult && state.phase == nil)
            #expect(checking ? state.notice == "Homebrew finished · inventory check stopped" : state.notice.contains("changes already made may remain"))
        }
    }
    @Test func followUpFailureHasImmediateActionableFeedbackAndKeepsEarlierInventory() async throws {
        let inventory = try BrewFixture.inventory()
        for (error, nextStep) in [(BrewError.followUpFailed("Owned read failure"), "Command finished. Recheck installed packages."),
                                  (.outcomeUnconfirmed, "Check the installed package before retrying.")] {
            let state = BrewState(read: { inventory }, prepare: { BrewReview(executable: inventory.executable, package: $0) }, perform: { _ in throw error })
            await state.read(); await state.prepare(nil); let review = try #require(state.review)
            await state.perform(review)
            #expect(state.notice.hasPrefix("Homebrew finished"))
            #expect(state.noticeDetail == nextStep)
            #expect(state.inventory == inventory && state.error != nil && state.hasUnreadResult)
            await state.read()
            #expect(state.error == nil && !state.hasUnreadResult && state.noticeDetail.contains("Inventory checked"))
        }
    }

    @Test func anotherReadVerifiesTheReviewedVersionAfterAFailedFinalCheck() async throws {
        let before = try BrewFixture.inventory(count: 2)
        let after = try BrewFixture.inventory(count: 2, firstVersions: ["2.0.0"])
        let package = try #require(before.packages.first { $0.canUpgrade && $0.kind == .formula })
        let gate = ReviewResponseGate(endpoint: "read")
        var reads = 0, commands = 0, preparations = 0
        let state = BrewState(read: {
            reads += 1
            if reads == 1 { return before }
            if reads == 2 { throw BrewError.invalidInventory }
            await gate.pause("read")
            return after
        }, prepare: {
            preparations += 1
            return BrewReview(executable: before.executable, package: $0)
        }, performWithProgress: { _, progress in
            commands += 1
            await progress(.checkingInventory)
            throw BrewError.followUpFailed("The first result read failed.")
        })
        await state.read(); state.selectedID = package.id
        await state.prepare(package); await state.perform(try #require(state.review))
        state.acknowledgeResult()
        await state.read()
        #expect(state.needsResultVerification && state.hasUnreadResult)
        #expect(state.operationPackage == package && state.packageResultHeading == "Result needs verification")
        await state.prepare(nil)
        #expect(preparations == 1 && state.review == nil)
        let reading = Task { await state.read() }
        await gate.waitUntilHeld()
        #expect(state.isVerifyingResult && state.statusTitle.contains(package.name))
        #expect(state.inventory == before && state.operationPackage == package)
        await gate.release(); await reading.value
        #expect(commands == 1 && state.inventory == after && !state.inventoryNeedsRefresh && !state.needsResultVerification)
        #expect(state.packageResultHeading == "Updated")
        #expect(state.notice == "\(package.name) updated" && state.resultConfirmed == true && state.hasUnreadResult)
        #expect(state.selected?.id == package.id && state.selectedOutsideResults)
    }

    @Test func stoppingBeforeTheReviewedCommandDoesNotRequireAnInventoryRead() async throws {
        let inventory = try BrewFixture.inventory()
        let package = try #require(inventory.packages.first { $0.canUpgrade })
        let gate = ReviewResponseGate(endpoint: "preflight")
        var commands = 0
        let state = BrewState(read: { inventory }, prepare: { BrewReview(executable: inventory.executable, package: $0) }, performWithProgress: { _, progress in
            await progress(.validating)
            await gate.pause("preflight")
            try Task.checkCancellation()
            commands += 1
            return inventory
        })
        await state.read(); await state.prepare(package); let review = try #require(state.review)
        let work = Task { await state.perform(review) }
        await gate.waitUntilHeld()
        state.requestStop()
        #expect(state.statusDetail.contains("before applying changes"))
        await gate.release(); await work.value
        #expect(commands == 0 && !state.inventoryNeedsRefresh && state.inventory == inventory)
        #expect(state.notice == "\(package.name) · stopped before changes")
        #expect(state.noticeDetail == "The reviewed command didn’t start.")
        await state.prepare(package)
        #expect(state.review?.package == package)
    }

    @Test func reviewRetriesRestoreOnlyThePreviousOutcomeAndRespectAcknowledgement() async throws {
        let initial = try BrewFixture.inventory(count: 12)
        let updated = try BrewFixture.inventory(count: 12, firstVersions: ["2.0.0"])
        let packages = initial.packages.filter { $0.kind == .formula && $0.canUpgrade }
        let first = try #require(packages.first)
        let second = try #require(packages.first { $0.id != first.id })
        let gate = ReviewResponseGate(endpoint: "retry")
        var tries = 0
        var commands: [String] = []
        let state = BrewState(read: { initial }, prepare: { package in
            if package?.id == second.id {
                tries += 1
                if tries == 2 { throw BrewError.invalidInventory }
                if tries == 3 { await gate.pause("retry") }
            }
            return BrewReview(executable: initial.executable, package: package)
        }, perform: { review in
            if let id = review.package?.id { commands.append(id) }
            return updated
        })
        await state.read(); await state.prepare(first); await state.perform(try #require(state.review))
        let result = try #require(state.lastPackageChange)
        #expect(state.hasUnreadResult && state.operationPackage?.id == first.id)

        await state.prepare(second)
        #expect(state.review?.package?.id == second.id && !state.isRunning)
        #expect(state.hasUnreadResult && state.operationPackage?.id == first.id)
        state.cancelReview()
        await state.prepare(second)
        #expect(state.review == nil && state.error != nil && state.operationPackage?.id == second.id)
        #expect(state.lastPackageChange == result)

        let retry = Task { await state.prepare(second) }
        await gate.waitUntilHeld()
        #expect(state.work == .preparing && state.packageActivity?.packageID == second.id)
        state.acknowledgeResult()
        await gate.release(); await retry.value
        #expect(state.review?.package?.id == second.id && state.error == nil)
        #expect(state.operationPackage?.id == first.id && state.packageActivity?.title == "Updated")
        #expect(state.resultConfirmed == true && !state.hasUnreadResult)
        #expect(state.lastPackageChange == result && commands == [first.id])
    }

    @Test func interruptionAndInstallationChangesCannotClaimAnUpgradeSucceeded() throws {
        let before = try BrewFixture.inventory(count: 1)
        let after = try BrewFixture.inventory(count: 1, firstVersions: ["2.0.0"])
        let package = try #require(before.packages.first { $0.kind == .formula })
        let review = BrewReview(executable: before.executable, package: package)
        let verification = try #require(BrewPendingVerification(review: review, commandFinished: false))
        #expect(verification.check(after).title == "\(package.name) · reviewed version found")
        let other = BrewInventory(executable: "/another/bin/brew", packages: after.packages, readAt: after.readAt, catalogRefreshedAt: nil)
        #expect(verification.check(other).title == "Homebrew installation changed")
        #expect(!verification.check(other).confirmed && verification.check(other).upgrade == nil)
    }
}
