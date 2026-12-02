import XCTest
@testable import EbbRuntime

final class BrewServiceTests: XCTestCase {
    func testInventoryUsesHomebrewVersionStatusAndKeepsSeparatePackageKinds() throws {
        let value = try BrewInventory.decode(BrewTestInventory.data(token: "sample"), executable: "/owned/bin/brew")
        XCTAssertEqual(value.packages.count, 2); XCTAssertEqual(Set(value.packages.map(\.id)).count, 2)
        let formula = try XCTUnwrap(value.packages.first { $0.kind == .formula })
        XCTAssertEqual(formula.available, "2.0.0_1"); XCTAssertTrue(formula.canUpgrade)
        XCTAssertEqual(Set(value.updates.map(\.id)), Set(value.packages.map(\.id))); XCTAssertEqual(value.packages.first { $0.kind == .cask }?.status, "Update reported · own updater")
    }
    func testIncompleteAndDuplicateDocumentsCannotSchedulePackages() throws {
        for text in [#"{"formulae":[]}"#, #"[]"#, #"{"formulae":null,"casks":[]}"#] {
            XCTAssertThrowsError(try BrewInventory.decode(Data(text.utf8), executable: "/owned/bin/brew"))
        }
        let input = try JSONSerialization.jsonObject(with: BrewTestInventory.data()) as! [String: Any]
        var duplicate = input; duplicate["formulae"] = (input["formulae"] as! [[String: Any]]) + (input["formulae"] as! [[String: Any]])
        XCTAssertThrowsError(try BrewInventory.decode(JSONSerialization.data(withJSONObject: duplicate), executable: "/owned/bin/brew"))
    }
    func testTokensCannotBecomeFlagsPathsOrShellCommands() throws {
        for token in ["--force", "/tmp/x", "../x", "a//b", "a/b/c/d", "x;touch /tmp/sentinel", "https://example.com/x", "x\u{0}y", "évil"] {
            XCTAssertThrowsError(try BrewInventory.decode(BrewTestInventory.data(token: token), executable: "/owned/bin/brew"), token)
        }
    }
    func testPinnedDisabledHeadAndUnknownPolicyAreReadOnly() throws {
        let base = try JSONSerialization.jsonObject(with: BrewTestInventory.data()) as! [String: Any]
        for variant in ["pinned", "disabled", "head", "unknown", "empty-catalog"] {
            var doc = base, rows = base["formulae"] as! [[String: Any]]
            if variant == "head" { rows[0]["installed"] = [["version": "HEAD-abc123"]] }
            else if variant == "unknown" { rows[0].removeValue(forKey: "pinned") }
            else if variant == "empty-catalog" { rows[0]["versions"] = ["stable": ""] }
            else { rows[0][variant] = true }
            doc["formulae"] = rows
            let inventory = try BrewInventory.decode(JSONSerialization.data(withJSONObject: doc), executable: "/owned/bin/brew")
            let formula = try XCTUnwrap(inventory.packages.first { $0.kind == .formula })
            XCTAssertFalse(formula.canUpgrade)
            if variant == "empty-catalog" {
                XCTAssertNil(formula.available)
                XCTAssertEqual(formula.upgradeBlock, .missingVersion)
            }
        }
    }
    func testReviewedUpgradeRevalidatesAndUsesOnlyTheNamedFormulaWithoutImplicitCleanup() async throws {
        let data = try BrewTestInventory.data(), recorder = BrewCommandRecorder([try BrewTestInventory.data()])
        let service = BrewService(executable: "/owned/bin/brew", home: "/owned/home", execute: recorder.run)
        let inventory = try await service.inventory(), formula = try XCTUnwrap(inventory.packages.first { $0.canUpgrade })
        let review = try await service.prepare(package: formula)
        let before = await recorder.calls; XCTAssertEqual(before.count, 1)
        _ = try await service.perform(review)
        let calls = await recorder.calls
        XCTAssertEqual(calls.map(\.arguments), [["info", "--json=v2", "--installed"], ["info", "--json=v2", "--installed", "--formula"], ["upgrade", "--formula", "studio/tools/sample"], ["info", "--json=v2", "--installed"]])
        XCTAssertEqual(calls[2].timeout, 1800)
        for call in calls {
            XCTAssertEqual(call.environment["HOMEBREW_NO_AUTO_UPDATE"], "1"); XCTAssertEqual(call.environment["HOMEBREW_NO_INSTALL_CLEANUP"], "1")
            XCTAssertEqual(call.environment["HOMEBREW_NO_AUTOREMOVE"], "1"); XCTAssertEqual(call.environment["HOMEBREW_NO_SUDO"], "1")
            XCTAssertEqual(call.environment["HOME"], "/owned/home"); XCTAssertNil(call.environment["GITHUB_TOKEN"])
        }
        do { _ = try await service.perform(review); XCTFail("Consumed review must fail") } catch BrewError.staleReview {}
        XCTAssertFalse(data.isEmpty)
    }
    func testUpgradeRequiresTheSameUniqueInstalledRecipeIncludingUndisplayedFields() async throws {
        let initial = try BrewTestInventory.data(token: "sample")
        let inventory = try BrewInventory.decode(initial, executable: "/owned/brew")
        let formula = try XCTUnwrap(inventory.packages.first { $0.kind == .formula })
        let document = try XCTUnwrap(JSONSerialization.jsonObject(with: initial) as? [String: [[String: Any]]])
        let row = try XCTUnwrap(document["formulae"]?.first)
        var changed = row
        changed["build_options"] = ["changed": true]
        for rows in [[changed], [row, row], []] {
            var preflight = document
            preflight["formulae"] = rows
            let recorder = BrewCommandRecorder([try JSONSerialization.data(withJSONObject: preflight)])
            let service = BrewService(executable: "/owned/brew", home: "/owned/home", execute: recorder.run)
            let review = try await service.prepare(package: formula)
            do { _ = try await service.perform(review); XCTFail("Unverified recipe ran") }
            catch BrewError.staleReview {}
            catch BrewError.invalidInventory {}
            let calls = await recorder.calls
            XCTAssertEqual(calls.map(\.arguments), [["info", "--json=v2", "--installed", "--formula"]])
        }
    }

    func testChangedInstalledVersionPreventsUpgrade() async throws {
        let data = try BrewTestInventory.data(), changed = try BrewTestInventory.data(version: "1.5.0")
        let recorder = BrewCommandRecorder([data, changed]), service = BrewService(executable: "/owned/bin/brew", home: "/owned/home", execute: recorder.run)
        let original = try await service.inventory(), package = try XCTUnwrap(original.packages.first { $0.canUpgrade })
        let review = try await service.prepare(package: package)
        do { _ = try await service.perform(review); XCTFail("Changed package must be reviewed again") } catch BrewError.staleReview {}
        let calls = await recorder.calls; XCTAssertEqual(calls.count, 2)
    }
    func testCatalogRefreshOnlyRequestsUpdateAndRecordsItsOwnFreshness() async throws {
        let recorder = BrewCommandRecorder([try BrewTestInventory.data()]), service = BrewService(executable: "/owned/bin/brew", home: "/owned/home", execute: recorder.run)
        let initial = try await service.inventory(); XCTAssertNil(initial.catalogRefreshedAt)
        let old = try await service.prepare(package: nil), current = try await service.prepare(package: nil)
        do { _ = try await service.perform(old); XCTFail("Replaced review") } catch BrewError.staleReview {}
        let result = try await service.perform(current); XCTAssertNotNil(result.catalogRefreshedAt)
        let calls = await recorder.calls; XCTAssertEqual(calls.map(\.arguments), [["info", "--json=v2", "--installed"], ["update"], ["info", "--json=v2", "--installed"]])
    }
    func testLateCancelledPreflightCannotStartAnUpgradeAndBusyOwnerIsRetained() async throws {
        let recorder = BrewCommandRecorder([try BrewTestInventory.data()], holdAt: 1)
        let service = BrewService(executable: "/owned/bin/brew", home: "/owned/home", execute: recorder.run)
        let initial = try await service.inventory(), review = try await service.prepare(package: XCTUnwrap(initial.packages.first { $0.canUpgrade }))
        let work = Task { try await service.perform(review) }; await recorder.waitUntilHeld(); work.cancel()
        do { _ = try await service.inventory(); XCTFail("Busy during owned preflight") } catch BrewError.busy {}
        await recorder.release()
        do { _ = try await work.value; XCTFail("Cancellation must propagate") } catch is CancellationError {}
        let calls = await recorder.calls; XCTAssertEqual(calls.count, 2)
        _ = try await service.inventory()
    }
    func testCompletedOperationAndFailedFollowUpAreNotReportedAsFailedUpgrade() async throws {
        let recorder = BrewCommandRecorder([try BrewTestInventory.data()], failureAt: 1)
        let service = BrewService(executable: "/owned/bin/brew", home: "/owned/home", execute: recorder.run)
        let review = try await service.prepare(package: nil)
        do { _ = try await service.perform(review); XCTFail("Follow-up must fail") }
        catch BrewError.followUpFailed(let detail) { XCTAssertTrue(detail.contains("17")) }
        let calls = await recorder.calls; XCTAssertEqual(calls.count, 2)
    }
    func testNonzeroCatalogResultKeepsFreshnessUnknownAndCanRetry() async throws {
        let recorder = BrewCommandRecorder([try BrewTestInventory.data()], failureAt: 0)
        let service = BrewService(executable: "/owned/bin/brew", home: "/owned/home", execute: recorder.run)
        let review = try await service.prepare(package: nil)
        do { _ = try await service.perform(review); XCTFail("Must preserve exit failure") }
        catch BrewError.commandFailed(let code, let detail) { XCTAssertEqual(code, 17); XCTAssertTrue(detail.contains("fixture")) }
        let result = try await service.inventory(); XCTAssertNil(result.catalogRefreshedAt)
    }
    func testConflictingBrewEnvironmentPreventsExecution() async throws {
        let recorder = BrewCommandRecorder([try BrewTestInventory.data()])
        let service = BrewService(executable: "/owned/bin/brew", home: "/owned/home", execute: recorder.run, checkConfiguration: { _, _ in throw BrewError.configuration("owned brew.env") })
        do { _ = try await service.inventory(); XCTFail("Configuration must stop before execution") } catch BrewError.configuration {}
        let calls = await recorder.calls; XCTAssertEqual(calls.count, 0)
    }
    func testDemoRejectsInventoryAndReviewBeforeLocatingHomebrew() async throws {
        let service = BrewService(environment: ["EBB_SANDBOX": "1"])
        do { _ = try await service.inventory(); XCTFail("Demo must not run Homebrew") } catch BrewError.demo {}
        do { _ = try await service.prepare(package: nil); XCTFail("Demo must not offer a review") } catch BrewError.demo {}
    }
    func testUserBrewEnvCanKeepCompatibleSettingsButCannotOverrideOperationPolicy() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("ebb-brew-env-" + UUID().uuidString)
        let directory = root.appendingPathComponent(".homebrew")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true); defer { try? FileManager.default.removeItem(at: root) }
        let file = directory.appendingPathComponent("brew.env")
        try "HOMEBREW_NO_ANALYTICS=1\nHOMEBREW_NO_INSTALL_CLEANUP=1\n".write(to: file, atomically: true, encoding: .utf8)
        try BrewConfiguration.checkOverrides(executable: root.appendingPathComponent("bin/brew").path, home: root.path)
        for line in ["HOMEBREW_NO_AUTO_UPDATE=\n", "HOMEBREW_NO_INSTALL_CLEANUP=\n", "HOMEBREW_FORCE_API_AUTO_UPDATE=1\n", "HOMEBREW_XDG_CONFIG_HOME=/owned/alternate\n", "SUDO_ASKPASS=/owned/tool\n"] {
            try line.write(to: file, atomically: true, encoding: .utf8)
            XCTAssertThrowsError(try BrewConfiguration.checkOverrides(executable: root.appendingPathComponent("bin/brew").path, home: root.path))
        }
    }
    func testNonRegularAndOversizedEnvironmentFilesAreRejectedWithoutBlocking() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("ebb-brew-env-bounds-" + UUID().uuidString), directory = root.appendingPathComponent(".homebrew")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true); defer { try? FileManager.default.removeItem(at: root) }
        let file = directory.appendingPathComponent("brew.env"), executable = root.appendingPathComponent("bin/brew").path
        try Data(repeating: 65, count: 65537).write(to: file)
        XCTAssertThrowsError(try BrewConfiguration.checkOverrides(executable: executable, home: root.path))
        try FileManager.default.removeItem(at: file); XCTAssertEqual(mkfifo(file.path, 0o600), 0)
        XCTAssertThrowsError(try BrewConfiguration.checkOverrides(executable: executable, home: root.path))
    }
    func testReplacingTheReviewedBrewExecutableRequiresANewReview() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("ebb-brew-identity-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true); defer { try? FileManager.default.removeItem(at: root) }
        let executable = root.appendingPathComponent("brew")
        try "#!/bin/sh\nexit 0\n".write(to: executable, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
        let recorder = BrewCommandRecorder([try BrewTestInventory.data()])
        let service = BrewService(executable: executable.path, home: root.path, execute: recorder.run, identify: BrewInstallationIdentity.read)
        let review = try await service.prepare(package: nil)
        try "#!/bin/sh\nexit 2\n".write(to: executable, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
        do { _ = try await service.perform(review); XCTFail("Changed executable must not run") } catch BrewError.staleReview {}
        let calls = await recorder.calls; XCTAssertTrue(calls.isEmpty)
    }
}
