import Foundation
import XCTest
@testable import EbbRuntime

@MainActor
final class EngineLauncherTests: XCTestCase {
    func testUnrelatedAndOutOfRangeProcessesAreRejected() {
        XCTAssertFalse(EngineProcessIdentity.isEbb(pid: Int(ProcessInfo.processInfo.processIdentifier)))
        XCTAssertFalse(EngineProcessIdentity.isEbb(pid: Int.max))
        XCTAssertFalse(EngineProcessIdentity.isAlive(pid: Int.max))
    }

    func testMalformedServerRecordFailsBeforeReadingOrLaunching() async throws {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("ebb-runtime-\(UUID().uuidString)", isDirectory: true)
        let state = home.appendingPathComponent(".local/state/ebb", isDirectory: true)
        let bundle = home.appendingPathComponent("Bundle", isDirectory: true)
        try FileManager.default.createDirectory(at: state, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: bundle, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        try Data("not json".utf8).write(to: state.appendingPathComponent("server.json"))
        try Data("secret-token-that-must-not-be-read".utf8).write(to: state.appendingPathComponent("ui-token"))

        let launcher = EngineLauncher(bundleURL: bundle, environment: [
            "EBB_HOME": home.path,
            "EBB_SANDBOX": "1",
            "EBB_PORT": "47432",
        ])
        do {
            _ = try await launcher.connect()
            XCTFail("malformed status should stop before launch")
        } catch let error as EngineLauncherError {
            XCTAssertEqual(error, .invalidServerRecord)
            XCTAssertEqual(launcher.ownership, .none)
        }
    }

    func testStoppingWithoutAnOwnedProcessDoesNotChangeTheMachine() async {
        let launcher = EngineLauncher(environment: [
            "EBB_HOME": "/private/tmp/ebb-runtime-test",
            "EBB_SANDBOX": "1",
            "EBB_PORT": "47433",
        ])
        await launcher.stop()
        XCTAssertEqual(launcher.ownership, .none)
    }

    func testOwnedReadinessRequiresBothTheChildPIDAndPort() {
        let record = EngineServerRecord(pid: 123, port: 47435, version: "0.8.6", daemon: false)
        XCTAssertTrue(record.belongsTo(pid: 123, port: 47435))
        XCTAssertFalse(record.belongsTo(pid: 124, port: 47435))
        XCTAssertFalse(record.belongsTo(pid: 123, port: 47436))
    }

    func testInvalidDiscoveryValuesCannotClaimChildOwnership() {
        for record in [
            EngineServerRecord(pid: 0, port: 47435, version: "0.8.6", daemon: false),
            EngineServerRecord(pid: Int.max, port: 47435, version: "0.8.6", daemon: false),
            EngineServerRecord(pid: 123, port: 0, version: "0.8.6", daemon: false),
            EngineServerRecord(pid: 123, port: 65536, version: "0.8.6", daemon: false),
        ] {
            XCTAssertFalse(record.isValid)
            XCTAssertFalse(record.belongsTo(pid: record.pid, port: record.port))
        }
    }

    func testChildOutputWakesConcurrentDiscoveryWaiters() async throws {
        let pipe = Pipe()
        let signal = EngineLaunchSignal(reader: pipe.fileHandleForReading)
        defer { signal.stop() }
        let waiting = expectation(description: "Both callers reached the startup wait")
        waiting.expectedFulfillmentCount = 2
        let woke = expectation(description: "One pipe notification reaches both callers")
        woke.expectedFulfillmentCount = 2
        let waiters = (0..<2).map { _ in
            Task {
                waiting.fulfill()
                try await signal.pause(nanoseconds: 30_000_000_000, after: false)
                woke.fulfill()
            }
        }
        defer { waiters.forEach { $0.cancel() } }
        await fulfillment(of: [waiting], timeout: 2)
        XCTAssertFalse(signal.observed)
        try pipe.fileHandleForWriting.write(contentsOf: Data("ready\n".utf8))
        await fulfillment(of: [woke], timeout: 2)
        XCTAssertTrue(signal.observed)
        for waiter in waiters { try await waiter.value }
    }

    func testChildExitWakesDiscoveryAndCancellationReleasesSilentWait() async throws {
        let pipe = Pipe()
        let signal = EngineLaunchSignal(reader: pipe.fileHandleForReading)
        defer { signal.stop() }
        let waiting = expectation(description: "The silent child has one discovery waiter")
        let cancelled = Task {
            waiting.fulfill()
            try await signal.pause(nanoseconds: 30_000_000_000, after: false)
        }
        await fulfillment(of: [waiting], timeout: 2)
        cancelled.cancel()
        do {
            try await cancelled.value
            XCTFail("The cancelled discovery wait returned a success")
        } catch is CancellationError {}
        XCTAssertFalse(signal.observed)

        let woke = expectation(description: "EOF wakes discovery to check the exit status")
        let pending = Task {
            try await signal.pause(nanoseconds: 30_000_000_000, after: false)
            woke.fulfill()
        }
        defer { pending.cancel() }
        try pipe.fileHandleForWriting.close()
        await fulfillment(of: [woke], timeout: 2)
        try await pending.value
        XCTAssertTrue(signal.observed)
    }
}
