import AppKit
import Darwin
import Testing
@testable import EbbRuntime

@MainActor
struct BrewLaunchGuardTests {
    @Test func initialRunningApplicationRefusesTheMonitorWithoutQuittingAnything() throws {
        let root = try BrewCaskFixture.root(); defer { try? FileManager.default.removeItem(at: root) }
        let app = try BrewCaskFixture.app(root), applications = try BrewApplicationReader.read([app.path])
        do {
            _ = try BrewLaunchMonitor(applications: applications, center: NotificationCenter(), running: { [BrewRunningApplication(path: app.path, bundleID: nil, name: "Owned Studio")] })
            Issue.record("Running application must refuse execution")
        } catch BrewError.applicationRunning(let name) { #expect(name == "Owned Studio") }
    }
    @Test nonisolated func matchingLaunchStopsTheOwnedFixtureProcessAndReapsItsLeader() async throws {
        let root = try BrewCaskFixture.root(); defer { try? FileManager.default.removeItem(at: root) }
        let app = try BrewCaskFixture.app(root), applications = try BrewApplicationReader.read([app.path]), ready = root.appendingPathComponent("pid")
        let monitor = try await BrewLaunchMonitor(applications: applications, center: NotificationCenter(), running: { [] })
        let starting = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let work = Task.detached {
            defer { starting.continuation.finish() }
            return try await BrewCaskExecution.guarded(applications: applications, makeMonitor: { monitor }, running: { [] }) {
                starting.continuation.yield(())
                return try await OwnedProcessRunner.run(executable: "/bin/sh", arguments: ["-c", "printf '%s' \"$$\" > \"$1\"; exec /bin/sleep 60", "owned-fixture", ready.path], environment: ["PATH": "/usr/bin:/bin"], timeout: 45)
            }
        }
        // Do not spend the process-readiness deadline waiting for makeMonitor's
        // MainActor hop while concurrent snapshot suites render. Start timing
        // only after the guard has actually entered its child operation.
        var entered = false
        for await _ in starting.stream { entered = true; break }
        guard entered else { _ = try await work.value; Issue.record("Guard finished without entering its operation"); return }
        // Wait off MainActor for a complete PID, not a newly created empty file.
        let deadline = Date().addingTimeInterval(20)
        var started: Int32?
        repeat {
            started = (try? String(contentsOf: ready, encoding: .utf8)).flatMap(Int32.init)
            if started != nil || Date() >= deadline { break }
            try await Task.sleep(nanoseconds: 10_000_000)
        } while true
        guard let pid = started else { work.cancel(); _ = try? await work.value; Issue.record("Owned fixture did not become ready"); return }
        await monitor.receive(BrewRunningApplication(path: app.path, bundleID: nil, name: "Owned Studio"))
        do { _ = try await work.value; Issue.record("Opening the app must stop its update") }
        catch BrewError.applicationOpened(let name) { #expect(name == "Owned Studio") }
        #expect(kill(pid, 0) == -1 && errno == ESRCH)
    }
    @Test func unrelatedLaunchDoesNotCancelTheOperation() async throws {
        let root = try BrewCaskFixture.root(); defer { try? FileManager.default.removeItem(at: root) }
        let app = try BrewCaskFixture.app(root), applications = try BrewApplicationReader.read([app.path])
        var monitor: BrewLaunchMonitor? = try BrewLaunchMonitor(applications: applications, center: NotificationCenter(), running: { [] })
        weak let retained = monitor
        monitor?.receive(BrewRunningApplication(path: root.appendingPathComponent("Other.app").path, bundleID: nil, name: "Other"))
        let target = try #require(monitor)
        let result = try await BrewCaskExecution.guarded(applications: applications, makeMonitor: { target }, running: { [] }) {
            OwnedProcessOutput(status: 0, output: Data("complete".utf8), diagnostic: "")
        }
        #expect(String(decoding: result.output, as: UTF8.self) == "complete")
        monitor = nil
        // The local target intentionally keeps it alive to this scope; stopped
        // subscriptions must still ignore any later launch callback.
        target.receive(BrewRunningApplication(path: app.path, bundleID: nil, name: "After stop"))
        #expect(retained != nil)
    }
    @Test func processFailureAndCallerCancellationBothSettleTheObserver() async throws {
        let root = try BrewCaskFixture.root(); defer { try? FileManager.default.removeItem(at: root) }
        let app = try BrewCaskFixture.app(root), applications = try BrewApplicationReader.read([app.path])
        let monitor = try BrewLaunchMonitor(applications: applications, center: NotificationCenter(), running: { [] })
        do {
            _ = try await BrewCaskExecution.guarded(applications: applications, makeMonitor: { monitor }, running: { [] }) { throw BrewError.processFailed(7) }
            Issue.record("Process error")
        } catch BrewError.processFailed(let code) { #expect(code == 7) }
        let second = try BrewLaunchMonitor(applications: applications, center: NotificationCenter(), running: { [] })
        let work = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await BrewCaskExecution.guarded(applications: applications, makeMonitor: { second }, running: { [] }) { throw BrewError.processFailed(99) }
        }
        do { _ = try await work.value; Issue.record("Cancelled") } catch is CancellationError {}
        second.stop()
    }
    @Test func monitorStopDoesNotRetainItThroughItsNotificationSubscriptions() throws {
        var monitor: BrewLaunchMonitor? = try BrewLaunchMonitor(applications: [], center: NotificationCenter(), running: { [] })
        weak let retained = monitor
        monitor?.stop(); monitor = nil
        #expect(retained == nil)
    }
}
