import EbbRuntime
import Testing
@testable import EbbDesktop

@MainActor
struct SystemActivityMonitorTests {
    @Test func resumedSessionRejectsLateUncancelledReading() async {
        let gate = SystemActivityReadGate()
        let monitor = SystemActivityMonitor(read: { try await gate.read(reset: $0) }, wait: { throw CancellationError() })
        let old = Task { await monitor.observe() }
        await gate.waitForRequests(1)
        monitor.suspend()
        let newer = Task { await monitor.observe() }
        await gate.waitForRequests(2)
        await gate.deliver(SystemActivityFixture.snapshot(12), at: 1)
        await newer.value
        await gate.deliver(SystemActivityFixture.snapshot(4), at: 0)
        await old.value
        #expect(monitor.latest?.uptime == 12)
        #expect(monitor.history.points.count == 1)
        #expect(await gate.requests == [true, true])
    }

    @Test func cancellationPreventsAPendingReadingFromPublishing() async {
        let gate = SystemActivityReadGate()
        var monitor: SystemActivityMonitor? = SystemActivityMonitor(read: { try await gate.read(reset: $0) }, wait: {})
        weak var weakMonitor = monitor
        let task = Task { [monitor] in await monitor?.observe() }
        await gate.waitForRequests(1)
        task.cancel()
        await gate.deliver(SystemActivityFixture.snapshot(), at: 0)
        await task.value
        #expect(monitor?.latest == nil)
        #expect(monitor?.history.points.isEmpty == true)
        #expect(monitor?.phase == .paused)
        monitor = nil
        #expect(weakMonitor == nil)
    }

    @Test func missingAllSourcesIsUnavailableButCPUOnlyReadingsAreAccepted() async {
        let missing = SystemActivityMonitor(read: { _ in SystemActivityFixture.snapshot(unavailable: true) }, wait: { throw CancellationError() })
        await missing.observe()
        if case .unavailable = missing.phase {} else { Issue.record("No sources must produce an unavailable state") }
        #expect(missing.latest == nil)
        let cpuOnly = SystemActivityMonitor(read: { _ in SystemActivityFixture.snapshot(cpuOnly: true) }, wait: { throw CancellationError() })
        await cpuOnly.observe()
        #expect(cpuOnly.latest?.hasReadings == true)
        #expect(cpuOnly.phase == .paused)
    }

    @Test func historyBoundsSampleCountTimeAndClockRestarts() {
        var history = SystemActivityHistory()
        for index in 1...500 { history.append(.init(SystemActivityFixture.snapshot(Double(index)))) }
        #expect(history.points.count == 120)
        #expect(history.points.first?.uptime == 381)
        history.append(.init(SystemActivityFixture.snapshot(1000)))
        #expect(history.points.count == 1)
        history.append(.init(SystemActivityFixture.snapshot(4)))
        #expect(history.points.map(\.uptime) == [4])
    }

    @Test func everyReaderSessionBeginsWithABaselineAndSubsequentReadsDoNotReset() async {
        let gate = SystemActivityReadGate()
        let monitor = SystemActivityMonitor(read: { try await gate.read(reset: $0) }, wait: {})
        let task = Task { await monitor.observe() }
        await gate.waitForRequests(1)
        await gate.deliver(SystemActivityFixture.snapshot(), at: 0)
        await gate.waitForRequests(2)
        task.cancel()
        await gate.deliver(SystemActivityFixture.snapshot(6), at: 1)
        await task.value
        #expect(await gate.requests == [true, false])
        #expect(monitor.latest?.uptime == 4)
    }
}
