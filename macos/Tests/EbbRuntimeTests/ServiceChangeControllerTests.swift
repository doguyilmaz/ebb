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
    @Test func reviewsWithTheFixedCommandAndForwardsTheConfirmedFingerprint() async throws {
        let token = String(repeating: "a", count: 64)
        let script = """
        printf '%s\\n' "$@" > "$EBB_TEST_ARGS"
        if [ "$2" = review ]; then
          printf '%s\\n' '{"action":"restart","available":true,"message":"Ready for review","currentVersion":"0.8.22","candidateVersion":"0.8.23","token":"\(token)"}'
        else
          printf '%s\\n' '{"id":"reviewed-fixture","action":"restart","phase":"queued"}'
        fi
        """
        try await withHelper(script) { bundle, environment, arguments in
            let controller = ServiceChangeController(bundleURL: bundle, environment: environment)
            let review = try await controller.review(.restart)
            #expect(review.available && review.token == token)
            #expect(try String(contentsOf: arguments, encoding: .utf8) == "daemon\nreview\nrestart\n")
            let queued = try await controller.start(.restart, expectedReview: review.token)
            #expect(queued.id == "reviewed-fixture")
            #expect(try String(contentsOf: arguments, encoding: .utf8) == "daemon\nchange\nrestart\n--expected-review\n\(token)\n")
        }
    }
    @Test func localStatusUsesTheFixedHelperWithoutAnHTTPConnection() async throws {
        try await withHelper(#"""
        printf '%s\n' "$@" > "$EBB_TEST_ARGS"
        printf '%s\n' '{"supported":true,"installed":true,"running":false,"waiting":false,"started":"","lastWorkAt":"","error":"","log":"","version":"0.8.23"}'
        """#) { bundle, environment, arguments in
            let status = try await ServiceChangeController(bundleURL: bundle, environment: environment).status()
            #expect(status.installed && !status.running && status.version == "0.8.23")
            #expect(try String(contentsOf: arguments, encoding: .utf8) == "daemon\nstatus\n--json\n")
        }
    }
    @Test func malformedOrMismatchedReviewsCannotAuthorizeAChange() async throws {
        for payload in [#"{"action":"uninstall","available":false,"message":"Different action"}"#, #"{"action":"restart","available":true,"message":"Missing fingerprint"}"#, #"{"action":"restart","available":true,"message":"Bad fingerprint","token":"not-a-review"}"#, #"{"action":"restart","available":false,"message":""}"#] {
            try await withHelper("printf '%s\\n' '\(payload)'") { bundle, environment, _ in
                do { _ = try await ServiceChangeController(bundleURL: bundle, environment: environment).review(.restart); Issue.record("malformed review accepted") }
                catch ServiceChangeLaunchError.invalidResponse {}
            }
        }
    }
    @Test func sampleReviewAndStatusDoNotLaunchTheHelper() async throws {
        try await withHelper("touch \"$EBB_TEST_ARGS\"") { bundle, environment, arguments in
            var sample = environment; sample["EBB_SANDBOX"] = "1"
            let controller = ServiceChangeController(bundleURL: bundle, environment: sample)
            let review = try await controller.review(.restart), status = try await controller.status()
            #expect(!review.available && review.reason == "sample-workspace" && !status.running)
            #expect(!FileManager.default.fileExists(atPath: arguments.path))
        }
    }
}
