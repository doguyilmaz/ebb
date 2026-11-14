import EbbCore
import Darwin
import Foundation
import XCTest
@testable import EbbRuntime

final class ServiceChangeReaderTests: XCTestCase {
    private func fixture() throws -> (URL, ServiceChangeReader) {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("ebb-service-reader-\(UUID().uuidString)")
        let state = home.appendingPathComponent(".local/state/ebb")
        try FileManager.default.createDirectory(at: state, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: home) }
        return (state, ServiceChangeReader(environment: ["EBB_HOME": home.path, "EBB_SANDBOX": "1", "EBB_PORT": "47435"]))
    }

    func testReadsOnlyTheRequestedChangeWhileTheEngineIsAbsent() async throws {
        let (state, reader) = try fixture()
        try Data(#"{"id":"current","action":"restart","phase":"restored","error":"fixture failure"}"#.utf8).write(to: state.appendingPathComponent("service-change.json"))
        let current = try await reader.read(id: "current")
        XCTAssertEqual(current?.phase, "restored")
        XCTAssertTrue(current?.isFinished == true)
        let stale = try await reader.read(id: "other")
        XCTAssertNil(stale)
        let engine = try await reader.enginePID()
        XCTAssertNil(engine)
    }

    func testReaderHandlesMissingAndOversizedStatus() async throws {
        let (state, reader) = try fixture()
        let missing = try await reader.read(id: "fixture")
        XCTAssertNil(missing)
        try Data(repeating: 0, count: 65_537).write(to: state.appendingPathComponent("service-change.json"))
        do { _ = try await reader.read(id: "fixture"); XCTFail("oversized status accepted") }
        catch { XCTAssertTrue(error.localizedDescription.contains("too large")) }
    }

    func testTracksChangedEnginePIDWithoutReadingAToken() async throws {
        let (state, reader) = try fixture()
        let record = state.appendingPathComponent("server.json")
        try Data(#"{"pid":123,"port":47435,"version":"0.8.7","daemon":false}"#.utf8).write(to: record)
        let first = try await reader.enginePID()
        XCTAssertEqual(first, 123)
        try Data(#"{"pid":124,"port":47435,"version":"0.8.7","daemon":true}"#.utf8).write(to: record)
        let second = try await reader.enginePID()
        XCTAssertEqual(second, 124)
    }

    func testLegacyDaemonAndUnknownProgressStayReadable() throws {
        let daemon = try JSONDecoder().decode(DaemonState.self, from: Data(#"{"supported":true,"installed":true,"running":true,"waiting":false,"started":"","lastWorkAt":"","error":"","log":""}"#.utf8))
        XCTAssertNil(daemon.change)
        XCTAssertNil(daemon.capabilities)
        let change = try JSONDecoder().decode(ServiceChange.self, from: Data(#"{"id":"current","action":"restart","phase":"future-phase"}"#.utf8))
        XCTAssertFalse(change.isFinished)
        XCTAssertEqual(change.summary, "Changing background service…")
    }

    func testInterruptedControllerIsRecoverableOnlyAfterItsLockIsReleased() async throws {
        let (state, reader) = try fixture()
        try Data(#"{"id":"current","action":"restart","phase":"restoring"}"#.utf8).write(to: state.appendingPathComponent("service-change.json"))
        try Data("{}".utf8).write(to: state.appendingPathComponent("service-change-backup.json"))
        let fd = Darwin.open(state.appendingPathComponent("service-transition.lock").path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        XCTAssertGreaterThanOrEqual(fd, 0)
        defer { Darwin.close(fd) }
        XCTAssertEqual(flock(fd, LOCK_EX | LOCK_NB), 0)
        let active = try await reader.latest()
        XCTAssertEqual(active?.phase, "restoring")
        XCTAssertEqual(flock(fd, LOCK_UN), 0)
        let interrupted = try await reader.latest()
        XCTAssertEqual(interrupted?.phase, "failed")
        XCTAssertEqual(interrupted?.recovery, true)
        XCTAssertEqual(interrupted?.summary, "The previous setup needs recovery.")
    }
}
