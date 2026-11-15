import Darwin
import Foundation
import XCTest
@testable import EbbRuntime

final class BackgroundControlServiceTests: XCTestCase {
    func testPauseAndResumeUseOnlyNamedAccountCommandsAndLeaveFilesUnchanged() async throws {
        let root = try BackgroundControlFixture.root(); defer { try? FileManager.default.removeItem(at: root) }
        let item = try BackgroundControlFixture.write(root), original = try Data(contentsOf: URL(fileURLWithPath: item.path))
        let fixture = BackgroundLaunchFixture(item: item), service = BackgroundControlService(home: root, uid: getuid(), execute: fixture.run)
        let pause = try await service.prepare(.pause, for: item)
        let before = await fixture.calls; XCTAssertTrue(before.allSatisfy { !["disable", "bootout"].contains($0.arguments[0]) })
        let paused = try await service.perform(pause)
        XCTAssertFalse(paused.loaded || paused.startupAllowed)
        let resume = try await service.prepare(.resume, for: item), resumed = try await service.perform(resume)
        XCTAssertTrue(resumed.loaded && resumed.startupAllowed)
        let calls = await fixture.calls, mutations = calls.filter { ["disable", "bootout", "enable", "bootstrap"].contains($0.arguments[0]) }
        let domain = "gui/" + String(getuid()), target = domain + "/" + item.label
        XCTAssertEqual(mutations.map(\.arguments), [["disable", target], ["bootout", target], ["enable", target], ["bootstrap", domain, item.path]])
        XCTAssertEqual(try Data(contentsOf: URL(fileURLWithPath: item.path)), original)
        XCTAssertTrue(calls.allSatisfy { $0.environment["PRIVATE_TOKEN"] == nil && $0.environment["PATH"] == "/usr/bin:/bin:/usr/sbin:/sbin" })
        do { _ = try await service.perform(resume); XCTFail("Consumed review must fail") } catch BackgroundControlError.staleReview {}
    }
    func testSourceChangesAndDifferentLoadedProgramCannotReuseReview() async throws {
        for changedFile in [false, true] {
            let root = try BackgroundControlFixture.root(); defer { try? FileManager.default.removeItem(at: root) }
            let item = try BackgroundControlFixture.write(root), fixture = BackgroundLaunchFixture(item: item)
            let service = BackgroundControlService(home: root, uid: getuid(), execute: fixture.run), review = try await service.prepare(.pause, for: item)
            if changedFile { _ = try BackgroundControlFixture.write(root, disabled: true) }
            else { await fixture.replaceProgram("/owned/unrelated-helper") }
            do { _ = try await service.perform(review); XCTFail("Changed source/registration must fail") } catch BackgroundControlError.staleReview {}
            let calls = await fixture.calls
            XCTAssertFalse(calls.contains { ["disable", "bootout", "enable", "bootstrap"].contains($0.arguments[0]) })
        }
    }
    func testProtectedSystemAndOutOfScopeItemsRefuseBeforeLaunchingACommand() async throws {
        let root = try BackgroundControlFixture.root(); defer { try? FileManager.default.removeItem(at: root) }
        for label in ["com.apple.owned", "com.doguyilmaz.ebb", "com.doguyilmaz.ebb.helper", "--flag", "a/b", "a\nvalue"] {
            let item = try BackgroundControlFixture.write(root, label: label), fixture = BackgroundLaunchFixture(item: item)
            let service = BackgroundControlService(home: root, uid: getuid(), execute: fixture.run)
            do { _ = try await service.prepare(.pause, for: item); XCTFail("Reserved/invalid identifier") } catch {}
            let calls = await fixture.calls; XCTAssertTrue(calls.isEmpty)
        }
        let item = BackgroundItem(path: root.appendingPathComponent("Library/LaunchAgents/helper.plist").path, label: "org.example.helper", executable: "/usr/bin/true", scope: .systemDaemons, status: .targetFound)
        let fixture = BackgroundLaunchFixture(item: item), service = BackgroundControlService(home: root, uid: getuid(), execute: fixture.run)
        do { _ = try await service.check(item); XCTFail("System domain") } catch BackgroundControlError.unsupported {}
        let calls = await fixture.calls; XCTAssertTrue(calls.isEmpty)
    }
    func testPauseFailureReportsPartialChangeWithoutLeakingCapturedOutput() async throws {
        let root = try BackgroundControlFixture.root(); defer { try? FileManager.default.removeItem(at: root) }
        let item = try BackgroundControlFixture.write(root), fixture = BackgroundLaunchFixture(item: item, failCommand: "bootout")
        let service = BackgroundControlService(home: root, uid: getuid(), execute: fixture.run), review = try await service.prepare(.pause, for: item)
        do { _ = try await service.perform(review); XCTFail("Must explain partial pause") }
        catch BackgroundControlError.partialChange(let detail) { XCTAssertTrue(detail.contains("code 17")); XCTAssertFalse(detail.contains("private")) }
        let current = try await service.check(item); XCTAssertTrue(current.loaded); XCTAssertFalse(current.startupAllowed)
    }
    func testCancelledMutationDrainsBeforeReuseAndCannotLoadAfterLateEnable() async throws {
        let root = try BackgroundControlFixture.root(); defer { try? FileManager.default.removeItem(at: root) }
        let item = try BackgroundControlFixture.write(root), fixture = BackgroundLaunchFixture(item: item, disabled: true, loaded: false, holdCommand: "enable")
        let service = BackgroundControlService(home: root, uid: getuid(), execute: fixture.run), review = try await service.prepare(.resume, for: item)
        let task = Task { try await service.perform(review) }; await fixture.waitUntilHeld(); task.cancel()
        do { _ = try await service.check(item); XCTFail("Owner must drain") } catch BackgroundControlError.busy {}
        await fixture.release()
        do { _ = try await task.value; XCTFail("Cancelled result cannot publish") } catch is CancellationError {}
        let calls = await fixture.calls; XCTAssertFalse(calls.contains { $0.arguments.first == "bootstrap" })
        let current = try await service.check(item); XCTAssertFalse(current.loaded); XCTAssertTrue(current.startupAllowed)
    }
    func testNonGUIContextAndUnconfirmedZeroExitAreDistinct() async throws {
        let root = try BackgroundControlFixture.root(); defer { try? FileManager.default.removeItem(at: root) }
        let item = try BackgroundControlFixture.write(root), fixture = BackgroundLaunchFixture(item: item)
        let service = BackgroundControlService(home: root, uid: getuid(), execute: fixture.run)
        await fixture.setContext("Background")
        do { _ = try await service.check(item); XCTFail("Wrong bootstrap context") } catch BackgroundControlError.unknownContext {}
        await fixture.setContext("Aqua"); let review = try await service.prepare(.pause, for: item); await fixture.ignoreChanges()
        do { _ = try await service.perform(review); XCTFail("Exit zero does not confirm requested state") } catch BackgroundControlError.partialChange(let detail) { XCTAssertTrue(detail.contains("wasn’t confirmed")) }
    }
    func testChangedExecutableCannotBeLoadedFromAnOldResumeReview() async throws {
        let root = try BackgroundControlFixture.root(); defer { try? FileManager.default.removeItem(at: root) }
        let item = try BackgroundControlFixture.write(root), fixture = BackgroundLaunchFixture(item: item, disabled: true, loaded: false)
        let service = BackgroundControlService(home: root, uid: getuid(), execute: fixture.run), review = try await service.prepare(.resume, for: item)
        try Data("replacement fixture bytes".utf8).write(to: URL(fileURLWithPath: item.executable!), options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: item.executable!)
        do { _ = try await service.perform(review); XCTFail("Changed executable must be reviewed again") } catch BackgroundControlError.staleReview {}
        let calls = await fixture.calls; XCTAssertFalse(calls.contains { ["enable", "bootstrap"].contains($0.arguments[0]) })
    }
    func testAConfigurationChangedAfterTheLastRequestCannotPublishConfirmedSuccess() async throws {
        let root = try BackgroundControlFixture.root(); defer { try? FileManager.default.removeItem(at: root) }
        let item = try BackgroundControlFixture.write(root), fixture = BackgroundLaunchFixture(item: item)
        let service = BackgroundControlService(home: root, uid: getuid(), execute: { executable, arguments, environment, timeout in
            let result = try await fixture.run(executable, arguments, environment, timeout)
            if arguments.first == "bootout" { _ = try BackgroundControlFixture.write(root, program: item.executable, disabled: true) }
            return result
        })
        let review = try await service.prepare(.pause, for: item)
        do { _ = try await service.perform(review); XCTFail("A replaced configuration needs another check, even after successful requests") }
        catch BackgroundControlError.partialChange(let detail) { XCTAssertTrue(detail.contains("changed")) }
    }
    func testRunnerFailuresUseHelperCopyAndDoNotExposeRawCapturedDetails() async throws {
        let root = try BackgroundControlFixture.root(); defer { try? FileManager.default.removeItem(at: root) }
        let item = try BackgroundControlFixture.write(root)
        let service = BackgroundControlService(home: root, uid: getuid(), execute: { _, _, _, _ in throw BrewError.timedOut })
        do { _ = try await service.check(item); XCTFail("Fixture timeout") }
        catch { XCTAssertTrue(error.localizedDescription.contains("helper request")); XCTAssertFalse(error.localizedDescription.contains("Homebrew")) }
    }
    func testDemoRefusesBeforeReadingRealAccountFiles() async {
        let service = BackgroundControlService(environment: ["EBB_SANDBOX": "1"])
        let item = BackgroundItem(path: "/not-a-real/agent.plist", label: "org.example.helper", executable: nil, scope: .userAgents, status: .unverified)
        do { _ = try await service.check(item); XCTFail("Demo") } catch BackgroundControlError.demo {} catch { XCTFail("Wrong error: \(error)") }
    }
}
