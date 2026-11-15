import XCTest
@testable import EbbRuntime

final class BrewManagementTests: XCTestCase {
    func testDuplicateRecipeCannotReplaceAnInstalledPackagesFingerprint() throws {
        var document = try JSONSerialization.jsonObject(with: data()) as! [String: Any]
        var rows = document["formulae"] as! [[String: Any]], uninstalled = rows[0]
        uninstalled["installed"] = []; uninstalled["uninstall"] = ["script": "/owned/other"]
        rows.append(uninstalled); document["formulae"] = rows
        XCTAssertThrowsError(try BrewInventory.decode(JSONSerialization.data(withJSONObject: document), executable: "/owned/brew"))
    }
    func testPinAndUnpinRevalidateAndConfirmObservedStateForBothPackageKinds() async throws {
        for cask in [false, true] {
            for pin in [false, true] {
                let before = try data(cask: cask, pinned: !pin), after = try data(cask: cask, pinned: pin)
                let package = try package(before), recorder = BrewCommandRecorder([before, before, Data(), after])
                let service = BrewService(executable: "/owned/brew", home: "/owned/home", execute: recorder.run)
                let review = try await service.prepare(pin ? .pin : .unpin, for: package)
                XCTAssertTrue(review.applications.isEmpty, "Pin changes must not require closing apps")
                let result = try await service.perform(review)
                XCTAssertEqual(result.packages.first?.pinned, pin)
                let calls = await recorder.calls
                XCTAssertEqual(calls[2].arguments, [pin ? "pin" : "unpin", cask ? "--cask" : "--formula", package.token])
                do { _ = try await service.perform(review); XCTFail("A mutation review is single-use") } catch BrewError.staleReview {}
            }
        }
    }
    func testPinnedUnknownAndUnresolvedPackagesCannotPrepareRemoval() async throws {
        for input in [try data(pinned: true), try data(pinned: nil), try data(cask: true, unresolved: true)] {
            let recorder = BrewCommandRecorder([input]), service = BrewService(executable: "/owned/brew", home: "/owned/home", execute: recorder.run)
            do { _ = try await service.prepare(.remove, for: package(input)); XCTFail("Unknown or pinned removal must fail") } catch BrewError.unsupportedManagement {}
            let calls = await recorder.calls; XCTAssertEqual(calls.count, 1)
        }
    }
    func testInstalledFormulaAndCaskDependentsBlockWithoutForceOrPreview() async throws {
        let input = try data(), recorder = BrewCommandRecorder([try data(), Data("studio/tools/client\ncloud-editor\n".utf8)])
        let service = BrewService(executable: "/owned/brew", home: "/owned/home", execute: recorder.run)
        let review = try await service.prepare(.remove, for: package(input))
        XCTAssertEqual(review.action, .remove(try package(input), .blocked(dependents: ["cloud-editor", "studio/tools/client"])))
        XCTAssertFalse(review.action.canPerform)
        do { _ = try await service.perform(review); XCTFail("Blocked review must not execute") } catch BrewError.staleReview {}
        let calls = await recorder.calls
        XCTAssertEqual(calls.map(\.arguments), [["info", "--json=v2", "--formula", "studio/tools/sample"], ["uses", "--installed", "--recursive", "studio/tools/sample"]])
    }
    func testAllFormulaVersionsAreReviewedAndRemovedWithoutDisablingDependencies() async throws {
        let input = try data(versions: ["1.0.0", "1.2.0"]), preview = Data("Would uninstall sample 1.0.0\nWould uninstall sample 1.2.0\n".utf8)
        let empty = Data(#"{"formulae":[],"casks":[]}"#.utf8)
        let recorder = BrewCommandRecorder([input, Data(), preview, input, Data(), preview, input, Data(), empty])
        let service = BrewService(executable: "/owned/brew", home: "/owned/home", execute: recorder.run)
        let review = try await service.prepare(.remove, for: package(input))
        let result = try await service.perform(review); XCTAssertTrue(result.packages.isEmpty)
        let calls = await recorder.calls
        XCTAssertEqual(calls[2].arguments, ["uninstall", "--formula", "--force", "--dry-run", "studio/tools/sample"])
        XCTAssertEqual(calls[5].arguments, calls[2].arguments)
        XCTAssertEqual(calls[7].arguments, ["uninstall", "--formula", "--force", "studio/tools/sample"])
        for call in calls {
            XCTAssertFalse(call.arguments.contains("--ignore-dependencies")); XCTAssertFalse(call.arguments.contains("--zap"))
            XCTAssertEqual(call.environment["HOMEBREW_NO_AUTOREMOVE"], "1"); XCTAssertEqual(call.environment["HOMEBREW_NO_SUDO"], "1")
        }
    }
    func testChangedDependentsOrPreviewRetireReviewBeforeMutation() async throws {
        let input = try data(), preview = Data("Would uninstall sample 1.0.0".utf8)
        for changedDependencies in [false, true] {
            let recorder = BrewCommandRecorder([input, Data(), preview, input, changedDependencies ? Data("new-client".utf8) : Data(), Data("Different removal effects".utf8)])
            let service = BrewService(executable: "/owned/brew", home: "/owned/home", execute: recorder.run)
            let review = try await service.prepare(.remove, for: package(input))
            do { _ = try await service.perform(review); XCTFail("Changed removal effects must be reviewed again") } catch BrewError.staleReview {}
            let calls = await recorder.calls
            XCTAssertFalse(calls.contains { $0.arguments.first == "uninstall" && !$0.arguments.contains("--dry-run") })
        }
    }
    func testUnknownRecipeFieldsInvalidateTargetButOtherPackageChangesDoNot() async throws {
        let input = try data(), changedRecipe = try data(extra: ["uninstall": ["script": "/owned/new-script"]])
        let recorder = BrewCommandRecorder([input, changedRecipe]), service = BrewService(executable: "/owned/brew", home: "/owned/home", execute: recorder.run)
        let review = try await service.prepare(.pin, for: package(input))
        do { _ = try await service.perform(review); XCTFail("Unknown recipe change must invalidate review") } catch BrewError.staleReview {}
        let calls = await recorder.calls; XCTAssertEqual(calls.count, 2)
        var document = try JSONSerialization.jsonObject(with: input) as! [String: Any]
        let other = try JSONSerialization.jsonObject(with: data(cask: true)) as! [String: Any]
        document["casks"] = other["casks"]
        let unrelated = try JSONSerialization.data(withJSONObject: document)
        let independent = BrewCommandRecorder([input, unrelated, Data(), try data(pinned: true)])
        let owner = BrewService(executable: "/owned/brew", home: "/owned/home", execute: independent.run)
        let independentReview = try await owner.prepare(.pin, for: package(input)); _ = try await owner.perform(independentReview)
        let independentCalls = await independent.calls; XCTAssertEqual(independentCalls.count, 4)
    }
    func testRecipeChangeDuringRemovalDryRunCannotReachMutation() async throws {
        let input = try data(), changed = try data(extra: ["uninstall": ["script": "/owned/changed-during-preview"]]), preview = Data("Would uninstall sample".utf8)
        let recorder = BrewCommandRecorder([input, Data(), preview, input, Data(), preview, changed])
        let service = BrewService(executable: "/owned/brew", home: "/owned/home", execute: recorder.run)
        let review = try await service.prepare(.remove, for: package(input))
        do { _ = try await service.perform(review); XCTFail("Changed recipe must retire the reviewed dry-run") } catch BrewError.staleReview {}
        let calls = await recorder.calls; XCTAssertEqual(calls.count, 7)
        XCTAssertEqual(calls[6].arguments, ["info", "--json=v2", "--formula", "studio/tools/sample"])
    }
    func testZeroExitDoesNotClaimAnUnconfirmedPinOrRemovalSucceeded() async throws {
        let input = try data(), recorder = BrewCommandRecorder([try data()])
        let service = BrewService(executable: "/owned/brew", home: "/owned/home", execute: recorder.run)
        let review = try await service.prepare(.pin, for: package(input))
        do { _ = try await service.perform(review); XCTFail("Must observe the pin") } catch BrewError.outcomeUnconfirmed {}
        let removal = BrewCommandRecorder([input, Data(), Data("Would uninstall sample".utf8), input, Data(), Data("Would uninstall sample".utf8), input, Data(), input])
        let remover = BrewService(executable: "/owned/brew", home: "/owned/home", execute: removal.run)
        let removalReview = try await remover.prepare(.remove, for: package(input))
        do { _ = try await remover.perform(removalReview); XCTFail("Must observe package absence") } catch BrewError.outcomeUnconfirmed {}
    }
    func testCancelledRemovalRevalidationDrainsBeforeAnotherOperationCanStart() async throws {
        let input = try data(), preview = Data("Would uninstall sample".utf8)
        let recorder = BrewCommandRecorder([input, Data(), preview, input, Data(), preview, input], holdAt: 5)
        let service = BrewService(executable: "/owned/brew", home: "/owned/home", execute: recorder.run)
        let review = try await service.prepare(.remove, for: package(input))
        let task = Task { try await service.perform(review) }; await recorder.waitUntilHeld(); task.cancel()
        do { _ = try await service.inventory(); XCTFail("Busy until owned preflight drains") } catch BrewError.busy {}
        await recorder.release()
        do { _ = try await task.value; XCTFail("Cancellation must propagate") } catch is CancellationError {}
        let calls = await recorder.calls; XCTAssertEqual(calls.count, 6)
        _ = try await service.inventory()
    }
    func testRemovalPreviewMustBeCompleteBoundedUTF8AndDependencyTokensCannotBeFlags() throws {
        for data in [Data([255]), Data("--ignore-dependencies".utf8), Data(repeating: 97, count: 262145)] {
            XCTAssertThrowsError(try BrewRemovalPreview.dependents(data))
        }
        for output in [Data(), Data([255]), Data(repeating: 65, count: 131073)] {
            XCTAssertThrowsError(try BrewRemovalPreview.text(OwnedProcessOutput(status: 0, output: output, diagnostic: "")))
        }
        XCTAssertEqual(try BrewRemovalPreview.dependents(Data("client\nclient\nother-client\n".utf8)), ["client", "other-client"])
    }
    func testCaskRemovalUsesAppGuardWithoutChecksumUpgradeOrForceFlags() async throws {
        let root = try BrewCaskFixture.root(); defer { try? FileManager.default.removeItem(at: root) }
        let app = try BrewCaskFixture.app(root), input = try BrewCaskFixture.data(paths: [app.path], checksum: nil)
        let preview = Data("Would uninstall owned-studio".utf8), empty = Data(#"{"formulae":[],"casks":[]}"#.utf8)
        let recorder = BrewCommandRecorder([input, preview, input, preview, input, Data(), empty])
        let service = BrewService(executable: "/owned/brew", home: root.path, execute: recorder.run, executeCask: { executable, arguments, environment, timeout, apps in
            XCTAssertEqual(apps.count, 1); XCTAssertEqual(apps.first?.path, app.path)
            return try await recorder.run(executable, arguments, environment, timeout)
        })
        let review = try await service.prepare(.remove, for: package(input)); _ = try await service.perform(review)
        let calls = await recorder.calls
        XCTAssertEqual(calls[5].arguments, ["uninstall", "--cask", "owned-studio"])
        XCTAssertTrue(FileManager.default.fileExists(atPath: app.path), "Injected executor does not mutate the fixture")
    }
    func testRunningCaskAndChangedBundleCannotReachRemovalExecutor() async throws {
        let root = try BrewCaskFixture.root(); defer { try? FileManager.default.removeItem(at: root) }
        let app = try BrewCaskFixture.app(root), input = try BrewCaskFixture.data(paths: [app.path])
        let preview = Data("Would uninstall owned-studio".utf8)
        for running in [false, true] {
            let recorder = BrewCommandRecorder([input, preview, input, preview, input])
            let service = BrewService(executable: "/owned/brew", home: root.path, execute: recorder.run, runningApplications: {
                running ? [BrewRunningApplication(path: nil, bundleID: "com.example.ebb-owned-studio", name: "Owned Studio")] : []
            })
            let review = try await service.prepare(.remove, for: package(input))
            if !running { _ = try BrewCaskFixture.app(root, version: "1.0.1") }
            do { _ = try await service.perform(review); XCTFail("Changed or running app must block") }
            catch BrewError.applicationRunning { XCTAssertTrue(running) }
            catch BrewError.staleReview { XCTAssertFalse(running) }
            let calls = await recorder.calls; XCTAssertEqual(calls.count, 5)
        }
    }
    private func package(_ data: Data) throws -> BrewPackage {
        let inventory = try BrewInventory.decode(data, executable: "/owned/brew")
        return try XCTUnwrap(inventory.packages.first { $0.kind == .formula } ?? inventory.packages.first)
    }
    private func data(cask: Bool = false, pinned: Bool? = false, versions: [String] = ["1.0.0"], unresolved: Bool = false, extra: [String: Any] = [:]) throws -> Data {
        var document = try JSONSerialization.jsonObject(with: cask ? BrewCaskFixture.data() : BrewTestInventory.data()) as! [String: Any]
        let key = cask ? "casks" : "formulae"
        var rows = document[key] as! [[String: Any]], row = rows[0]
        if let pinned { row["pinned"] = pinned } else { row.removeValue(forKey: "pinned") }
        if cask { if unresolved { row.removeValue(forKey: "artifacts") } }
        else { row["installed"] = versions.map { ["version": $0] } }
        for (key, value) in extra { row[key] = value }
        rows[0] = row; document[key] = rows; document[cask ? "formulae" : "casks"] = []
        return try JSONSerialization.data(withJSONObject: document)
    }
}
