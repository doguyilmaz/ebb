import XCTest
@testable import EbbRuntime

final class BrewProgressTests: XCTestCase {
    func testPhasesTrackActualCommandBoundariesForCatalogAndFormula() async throws {
        let data = try BrewTestInventory.data()
        for catalog in [false, true] {
            let commands = BrewCommandRecorder([data]), phases = BrewPhaseRecorder()
            let service = BrewService(executable: "/owned/brew", home: "/owned/home", execute: commands.run)
            let package = try XCTUnwrap(BrewInventory.decode(data, executable: "/owned/brew").packages.first { $0.kind == .formula })
            let review = try await service.prepare(package: catalog ? nil : package)
            _ = try await service.perform(review) { phase in await phases.record(phase, commands: commands.calls.count) }
            let observed = await phases.phases, counts = await phases.commandCounts
            XCTAssertEqual(observed, [.validating, .applying, .checkingInventory])
            XCTAssertEqual(counts, catalog ? [0, 0, 1] : [0, 1, 2])
        }
    }
    func testStaleReviewAndFailedCommandDoNotReportSuccessfulCommandCompletion() async throws {
        let data = try BrewTestInventory.data()
        for stale in [true, false] {
            let commands = BrewCommandRecorder([stale ? try BrewTestInventory.data(version: "1.5.0") : data], failureAt: stale ? nil : 1)
            let phases = BrewPhaseRecorder(), service = BrewService(executable: "/owned/brew", home: "/owned/home", execute: commands.run)
            let package = try XCTUnwrap(BrewInventory.decode(data, executable: "/owned/brew").packages.first { $0.kind == .formula })
            let review = try await service.prepare(package: package)
            do { _ = try await service.perform(review) { phase in await phases.record(phase, commands: commands.calls.count) }; XCTFail("Expected refusal/failure") }
            catch BrewError.staleReview { XCTAssertTrue(stale) }
            catch BrewError.commandFailed { XCTAssertFalse(stale) }
            let observed = await phases.phases
            XCTAssertEqual(observed, stale ? [.validating] : [.validating, .applying])
        }
    }
    func testCancellationDuringProgressDeliveryCannotStartTheNextCommand() async throws {
        let data = try BrewTestInventory.data()
        for phase in [BrewExecutionPhase.validating, .applying, .checkingInventory] {
            let commands = BrewCommandRecorder([data]), phases = BrewPhaseRecorder(hold: phase)
            let service = BrewService(executable: "/owned/brew", home: "/owned/home", execute: commands.run)
            let package = try XCTUnwrap(BrewInventory.decode(data, executable: "/owned/brew").packages.first { $0.kind == .formula })
            let review = try await service.prepare(package: package)
            let work = Task { try await service.perform(review) { value in await phases.record(value, commands: commands.calls.count) } }
            await phases.waitUntilHeld()
            do { _ = try await service.inventory(); XCTFail("Ownership must remain held") } catch BrewError.busy {}
            work.cancel(); await phases.release()
            do { _ = try await work.value; XCTFail("Cancellation must propagate") } catch is CancellationError {}
            let count = await commands.calls.count
            XCTAssertEqual(count, phase == .validating ? 0 : phase == .applying ? 1 : 2)
        }
    }
    func testInstallationIsRecheckedAfterProgressDeliveryBeforeMutation() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("ebb-brew-progress-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let executable = root.appendingPathComponent("brew")
        try "#!/bin/sh\nexit 0\n".write(to: executable, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
        let commands = BrewCommandRecorder([try BrewTestInventory.data()])
        let service = BrewService(executable: executable.path, home: root.path, execute: commands.run, identify: BrewInstallationIdentity.read)
        let review = try await service.prepare(package: nil)
        do {
            _ = try await service.perform(review) { phase in
                if phase == .applying {
                    // The observer suspension cannot create a bypass of final identity checks.
                    try! "#!/bin/sh\nexit 2\n".write(to: executable, atomically: true, encoding: .utf8)
                    try! FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
                }
            }
            XCTFail("Replaced installation must not execute")
        } catch BrewError.staleReview {}
        let calls = await commands.calls; XCTAssertTrue(calls.isEmpty)
    }
    func testFailedFollowUpHasReachedCheckingButNeverClaimsAnInventoryResult() async throws {
        let commands = BrewCommandRecorder([try BrewTestInventory.data()], failureAt: 1), phases = BrewPhaseRecorder()
        let service = BrewService(executable: "/owned/brew", home: "/owned/home", execute: commands.run)
        let review = try await service.prepare(package: nil)
        do { _ = try await service.perform(review) { phase in await phases.record(phase, commands: commands.calls.count) }; XCTFail("Expected failed read") }
        catch BrewError.followUpFailed {}
        let observed = await phases.phases
        XCTAssertEqual(observed, [.validating, .applying, .checkingInventory])
    }
}
