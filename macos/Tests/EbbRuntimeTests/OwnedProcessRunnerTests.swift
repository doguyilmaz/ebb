import Darwin
import XCTest
@testable import EbbRuntime

final class OwnedProcessRunnerTests: XCTestCase {
    func testLiteralArgumentsCleanEnvironmentAndOwnedWorkingDirectory() async throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        let script = try executable(root, "printf '%s|%s|%s|%s' \"$1\" \"$PWD\" \"$HOME\" \"${EBB_PROCESS_SENTINEL-unset}\"")
        let literal = "--flag; $(touch sentinel) `touch sentinel` 東京"
        let result = try await OwnedProcessRunner.run(executable: script.path, arguments: [literal], environment: ["HOME": root.path, "PATH": "/usr/bin:/bin", "PWD": "/"], timeout: 5)
        XCTAssertEqual(result.status, 0); XCTAssertEqual(String(decoding: result.output, as: UTF8.self), literal + "|/|" + root.path + "|unset")
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("sentinel").path))
    }
    func testPipesDrainTogetherAndDiagnosticsHaveBoundedTail() async throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        let script = try executable(root, "i=0; while [ $i -lt 2500 ]; do printf '12345678901234567890123456789012345678901234567890123456789012345678901234567890' >&2; i=$((i+1)); done; printf 'tail-marker' >&2; printf '{\"ok\":true}'")
        let result = try await OwnedProcessRunner.run(executable: script.path, arguments: [], environment: [:], timeout: 5)
        XCTAssertEqual(result.status, 0); XCTAssertEqual(String(decoding: result.output, as: UTF8.self), #"{"ok":true}"#)
        XCTAssertLessThanOrEqual(result.diagnostic.utf8.count, 65536); XCTAssertTrue(result.diagnostic.hasSuffix("tail-marker"))
    }
    func testNonzeroExitAndMissingExecutableAreDistinct() async throws {
        let result = try await OwnedProcessRunner.run(executable: "/bin/sh", arguments: ["-c", "printf owned-error >&2; exit 23"], environment: [:], timeout: 5)
        XCTAssertEqual(result.status, 23); XCTAssertEqual(result.diagnostic, "owned-error")
        do { _ = try await OwnedProcessRunner.run(executable: "/no/such/ebb-owned-executable", arguments: [], environment: [:], timeout: 1); XCTFail("Missing executable") }
        catch BrewError.processFailed(let code) { XCTAssertEqual(code, ENOENT) }
    }
    func testOutputFloodStopsWithinTheDeadlineInsteadOfStarvingCancellation() async throws {
        let start = Date()
        do { _ = try await OwnedProcessRunner.run(executable: "/bin/sh", arguments: ["-c", "while :; do printf 1234567890; done"], environment: [:], timeout: 3, outputLimit: 1024); XCTFail("Output cap") }
        catch BrewError.outputLimit {}
        XCTAssertLessThan(Date().timeIntervalSince(start), 5)
    }
    func testTimeoutEscalatesTermIgnoringOwnedChildAndReapsIt() async throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        let pidFile = root.appendingPathComponent("pid")
        let script = try executable(root, "trap '' TERM; printf '%s' \"$$\" > \"$1\"; while :; do /bin/sleep 1; done")
        do { _ = try await OwnedProcessRunner.run(executable: script.path, arguments: [pidFile.path], environment: [:], timeout: 3); XCTFail("Deadline") }
        catch BrewError.timedOut {}
        let pid = try XCTUnwrap(Int32(String(contentsOf: pidFile, encoding: .utf8)))
        XCTAssertEqual(kill(pid, 0), -1); XCTAssertEqual(errno, ESRCH)
    }
    func testCancellationStopsTheOwnedProcessGroupBeforeReuse() async throws {
        let root = try directory(); defer { try? FileManager.default.removeItem(at: root) }
        let ready = root.appendingPathComponent("ready"), child = root.appendingPathComponent("child")
        let script = try executable(root, "/bin/sleep 30 & child=$!; printf '%s' \"$child\" > \"$2\"; printf ready > \"$1\"; wait")
        let task = Task { try await OwnedProcessRunner.run(executable: script.path, arguments: [ready.path, child.path], environment: [:], timeout: 5) }
        let deadline = Date().addingTimeInterval(3)
        while !FileManager.default.fileExists(atPath: ready.path) && Date() < deadline { try await Task.sleep(nanoseconds: 10_000_000) }
        guard FileManager.default.fileExists(atPath: ready.path) else { task.cancel(); _ = try? await task.value; return XCTFail("Fixture never started") }
        task.cancel()
        do { _ = try await task.value; XCTFail("Cancelled") } catch is CancellationError {}
        let pid = try XCTUnwrap(Int32(String(contentsOf: child, encoding: .utf8)))
        // A descendant may briefly remain as a reparented zombie; it must no
        // longer be executing after the owned process-group stop has settled.
        XCTAssertTrue(kill(pid, 0) == -1 || !isExecuting(pid))
        let result = try await OwnedProcessRunner.run(executable: "/usr/bin/printf", arguments: ["reused"], environment: [:], timeout: 2)
        XCTAssertEqual(String(decoding: result.output, as: UTF8.self), "reused")
    }
    func testAlreadyCancelledCallDoesNotSpawn() async throws {
        let task = Task { withUnsafeCurrentTask { $0?.cancel() }; return try await OwnedProcessRunner.run(executable: "/bin/sleep", arguments: ["30"], environment: [:], timeout: 5) }
        do { _ = try await task.value; XCTFail("Must cancel") } catch is CancellationError {}
    }
    func testInvalidArgumentsCannotSilentlyTruncateTheCommand() async throws {
        do { _ = try await OwnedProcessRunner.run(executable: "/usr/bin/printf", arguments: ["literal\0hidden"], environment: [:], timeout: 1); XCTFail("NUL argument") }
        catch BrewError.processUnavailable {}
        do { _ = try await OwnedProcessRunner.run(executable: "/usr/bin/printf", arguments: [], environment: [:], timeout: .nan); XCTFail("Nonfinite budget") }
        catch BrewError.processUnavailable {}
    }
    private func directory() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ebb-owned-process-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true); return url
    }
    private func executable(_ directory: URL, _ body: String) throws -> URL {
        let file = directory.appendingPathComponent("fixture")
        try ("#!/bin/sh\n" + body + "\n").write(to: file, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: file.path); return file
    }
    private func isExecuting(_ pid: Int32) -> Bool {
        var info = proc_bsdinfo()
        let size = MemoryLayout<proc_bsdinfo>.stride
        let read = proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, Int32(size))
        return read == size && info.pbi_status != SZOMB
    }
}
