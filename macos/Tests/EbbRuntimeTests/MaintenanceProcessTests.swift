import Darwin
import Foundation
import XCTest
@testable import EbbRuntime

final class MaintenanceProcessTests: XCTestCase {
    func testSuccessFailureAndUnavailableToolsLeaveTheRunnerReusable() async throws {
        let runner = BoundedMaintenanceProcess()
        try await runner.run(.init(executable: "/usr/bin/true", arguments: []))
        do {
            try await runner.run(.init(executable: "/usr/bin/false", arguments: []))
            XCTFail("A nonzero exit must not be reported as success")
        } catch let error as MaintenanceError { XCTAssertEqual(error, .failed(1)) }
        do {
            try await runner.run(.init(executable: "/no-such-ebb-maintenance-tool", arguments: []))
            XCTFail("Missing tools must not be reported as success")
        } catch let error as MaintenanceError { XCTAssertEqual(error, .unavailable) }
        try await runner.run(.init(executable: "/usr/bin/true", arguments: []))
    }

    func testTimeoutStopsAnOwnedChildThatIgnoresTerminateAndReapsItBeforeReturning() async throws {
        let marker = FileManager.default.temporaryDirectory.appendingPathComponent("ebb-maintenance-timeout-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: marker) }
        let runner = BoundedMaintenanceProcess()
        let start = ProcessInfo.processInfo.systemUptime
        do {
            // This shell exists only in the test fixture and execs the sleeper:
            // it creates no grandchild. Production tasks never run a shell.
            try await runner.run(.init(executable: "/bin/sh", arguments: ["-c", "trap '' TERM; echo $$ > \"$1\"; exec /bin/sleep 30", "fixture", marker.path], timeoutSeconds: 2))
            XCTFail("A stuck child must not complete successfully")
        } catch let error as MaintenanceError { XCTAssertEqual(error, .timedOut) }
        XCTAssertLessThan(ProcessInfo.processInfo.systemUptime - start, 8)
        let recorded = try XCTUnwrap(try? String(contentsOf: marker, encoding: .utf8),
                                     "The fixture must install its TERM handler before the deadline")
        let pid = try XCTUnwrap(Int32(recorded.trimmingCharacters(in: .whitespacesAndNewlines)))
        XCTAssertEqual(Darwin.kill(pid, 0), -1, "The owned child must be gone before the runner completes")
        try await runner.run(.init(executable: "/usr/bin/true", arguments: []))
    }

    func testCancellationWaitsForTheChildAndRejectsAnOverlappingRun() async throws {
        let marker = FileManager.default.temporaryDirectory.appendingPathComponent("ebb-maintenance-cancel-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: marker) }
        let runner = BoundedMaintenanceProcess()
        let task = Task {
            try await runner.run(.init(executable: "/bin/sh", arguments: ["-c", "echo $$ > \"$1\"; exec /bin/sleep 30", "fixture", marker.path]))
        }
        let deadline = Date().addingTimeInterval(3)
        while !FileManager.default.fileExists(atPath: marker.path), Date() < deadline {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        guard FileManager.default.fileExists(atPath: marker.path) else {
            task.cancel(); _ = await task.result
            return XCTFail("The owned fixture did not start")
        }
        do {
            try await runner.run(.init(executable: "/usr/bin/true", arguments: []))
            XCTFail("Maintenance processes must not overlap")
        } catch let error as MaintenanceError { XCTAssertEqual(error, .busy) }
        task.cancel()
        do { try await task.value; XCTFail("Cancellation must remain cancellation") }
        catch is CancellationError { }
        let pid = try XCTUnwrap(Int32(String(contentsOf: marker).trimmingCharacters(in: .whitespacesAndNewlines)))
        XCTAssertEqual(Darwin.kill(pid, 0), -1)
        try await runner.run(.init(executable: "/usr/bin/true", arguments: []))
    }

    func testContinuousOutputCannotFillAPipeOrPreventTimeout() async throws {
        let runner = BoundedMaintenanceProcess()
        do {
            try await runner.run(.init(executable: "/usr/bin/yes", arguments: ["owned-test-output"], timeoutSeconds: 0.05))
            XCTFail("The output fixture must be stopped by its deadline")
        } catch let error as MaintenanceError { XCTAssertEqual(error, .timedOut) }
    }

    func testDemoServiceCannotRunRealSystemMaintenance() async throws {
        let service = MaintenanceService(environment: ["EBB_SANDBOX": "1"])
        do {
            try await service.run(.finderPreviews)
            XCTFail("Demo must not run host maintenance")
        } catch let error as MaintenanceError { XCTAssertEqual(error, .demo) }
    }
}
