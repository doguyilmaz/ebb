import Foundation
import Testing
@testable import EbbRuntime

struct ServiceChangeControllerTests {
    private func withHelper(_ script: String, _ body: (URL, [String: String], URL) async throws -> Void) async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("ebb-service-controller-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let bundle = directory.appendingPathComponent("Fixture.app")
        let helpers = bundle.appendingPathComponent("Contents/Helpers")
        try FileManager.default.createDirectory(at: helpers, withIntermediateDirectories: true)
        let executable = helpers.appendingPathComponent("ebb")
        try Data(("#!/bin/sh\n" + script).utf8).write(to: executable)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
        let arguments = directory.appendingPathComponent("arguments")
        try await body(bundle, ["PATH": "/usr/bin:/bin", "EBB_TEST_ARGS": arguments.path], arguments)
    }

    @Test func startsFixedBundledHandshakeWithoutHTTP() async throws {
        try await withHelper(#"""
        printf '%s\n' "$@" > "$EBB_TEST_ARGS"
        printf '%s\n' '{"id":"owned-fixture","action":"recover","phase":"queued"}'
        """#) { bundle, environment, arguments in
            let change = try await ServiceChangeController(bundleURL: bundle, environment: environment).start(.recover)
            #expect(change.id == "owned-fixture")
            #expect(try String(contentsOf: arguments, encoding: .utf8) == "daemon\nchange\nrecover\n")
        }
    }

    @Test func sampleWorkspaceRefusesBeforeLaunching() async throws {
        try await withHelper("touch \"$EBB_TEST_ARGS\"") { bundle, environment, arguments in
            var sample = environment
            sample["EBB_SANDBOX"] = "1"
            do { _ = try await ServiceChangeController(bundleURL: bundle, environment: sample).start(.install); Issue.record("sample started a service") }
            catch ServiceChangeLaunchError.sampleWorkspace { }
            #expect(!FileManager.default.fileExists(atPath: arguments.path))
        }
    }

    @Test func reportsControllerFailureWithoutWaitingForAnEngine() async throws {
        try await withHelper("printf '%s' 'fixture refusal' >&2\nexit 23") { bundle, environment, _ in
            do { _ = try await ServiceChangeController(bundleURL: bundle, environment: environment).start(.restart); Issue.record("failure hidden") }
            catch ServiceChangeLaunchError.failed(let message) { #expect(message == "fixture refusal") }
        }
    }

    @Test func timeoutWaitsForOwnedHandshakeExit() async throws {
        try await withHelper("exec /bin/sleep 10") { bundle, environment, _ in
            let controller = ServiceChangeController(bundleURL: bundle, environment: environment, handshakeTimeout: 0.05)
            do { _ = try await controller.start(.restart); Issue.record("stalled handshake accepted") }
            catch ServiceChangeLaunchError.timedOut { }
            // A second call reaches its own timeout rather than a stale busy owner.
            do { _ = try await controller.start(.recover); Issue.record("stalled retry accepted") }
            catch ServiceChangeLaunchError.timedOut { }
        }
    }
}
