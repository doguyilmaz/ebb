import Foundation
import Testing
@testable import EbbRuntime

struct SystemActivityReducerTests {
    private func sample(_ time: Double, cpu: SystemActivityCPUTicks? = nil, disks: [UInt64: SystemActivityIOCounters]? = nil, network: SystemActivityNetworkCounter? = nil, processes: [SystemActivityProcessCounter] = []) -> SystemActivityRawSample {
        SystemActivityRawSample(uptime: time, logicalCPUs: 8, cpu: cpu, memory: nil, disks: disks, network: network, processes: processes)
    }

    @Test func firstReadingKeepsRatesUnknownInsteadOfInventingZero() {
        var reducer = SystemActivityReducer()
        let first = reducer.append(sample(1, cpu: .init(user: 10, system: 20, idle: 70), disks: [1: .init(read: 10, write: 10)], network: .init(id: "en0", name: "Wi-Fi", counters: .init(read: 10, write: 10))))
        #expect(first.cpuUsage == nil)
        #expect(first.diskRate == nil)
        #expect(first.networkRate == nil)
    }

    @Test func idleAndMeasuredUsageAreDifferentFromUnavailable() throws {
        var reducer = SystemActivityReducer()
        _ = reducer.append(sample(1, cpu: .init(user: 10, system: 20, idle: 70)))
        let busy = reducer.append(sample(3, cpu: .init(user: 30, system: 30, idle: 140)))
        #expect(abs(try #require(busy.cpuUsage) - 0.3) < 0.0001)
        let idle = reducer.append(sample(5, cpu: .init(user: 30, system: 30, idle: 240)))
        #expect(idle.cpuUsage == 0)
    }

    @Test func cpuTickWrapUsesTheNativeCounterWidth() throws {
        var reducer = SystemActivityReducer()
        _ = reducer.append(sample(1, cpu: .init(user: .max - 2, system: 0, idle: 0)))
        let value = reducer.append(sample(3, cpu: .init(user: 2, system: 0, idle: 5)))
        #expect(abs(try #require(value.cpuUsage) - 0.5) < 0.0001)
    }

    @Test func ioUsesRealElapsedTimeAndResetsForTopologyOrCounterChanges() throws {
        var reducer = SystemActivityReducer()
        let old = sample(1, disks: [1: .init(read: 100, write: 50)], network: .init(id: "en0:1", name: "Wi-Fi", counters: .init(read: 100, write: 50)))
        _ = reducer.append(old)
        let measured = reducer.append(sample(3, disks: [1: .init(read: 500, write: 150)], network: .init(id: "en0:1", name: "Wi-Fi", counters: .init(read: 900, write: 250))))
        #expect(measured.diskRate == .init(read: 200, write: 50))
        #expect(measured.networkRate == .init(read: 400, write: 100))
        let reset = reducer.append(sample(5, disks: [2: .init(read: 10_000, write: 10_000)], network: .init(id: "en1:2", name: "Ethernet", counters: .init(read: 10_000, write: 10_000))))
        #expect(reset.diskRate == nil && reset.networkRate == nil)
        let rolledBack = reducer.append(sample(7, disks: [2: .init(read: 5, write: 5)], network: .init(id: "en1:2", name: "Ethernet", counters: .init(read: 5, write: 5))))
        #expect(rolledBack.diskRate == nil && rolledBack.networkRate == nil)
    }

    @Test(arguments: [0.0, -1.0, 20.0, Double.nan]) func invalidOrSuspendedIntervalsStartANewBaseline(_ delta: Double) {
        var reducer = SystemActivityReducer()
        _ = reducer.append(sample(100, cpu: .init(user: 10, system: 0, idle: 0)))
        let next = reducer.append(sample(100 + delta, cpu: .init(user: 20, system: 0, idle: 20)))
        #expect(next.cpuUsage == nil)
    }

    @Test func processIdentityProtectsAgainstPIDReuseAndPreservesMulticorePercent() throws {
        var reducer = SystemActivityReducer()
        let id = SystemActivityProcessID(pid: 42, startSeconds: 1)
        _ = reducer.append(sample(1, processes: [.init(id: id, name: "Worker", cpuNanoseconds: 100, sampledAt: 1, residentBytes: 500)]))
        let next = reducer.append(sample(3, processes: [.init(id: id, name: "Worker", cpuNanoseconds: 3_000_000_100, sampledAt: 3, residentBytes: 500)]))
        #expect(abs(try #require(next.topCPU.first?.cpuPercent) - 150) < 0.0001)
        let reused = reducer.append(sample(5, processes: [.init(id: .init(pid: 42, startSeconds: 2), name: "Different worker", cpuNanoseconds: 9_000_000_000, sampledAt: 5, residentBytes: 100)]))
        #expect(reused.topCPU.first?.cpuPercent == nil)
    }

    @Test func retainedProcessResultsAreBoundedForBothSortOrders() {
        var reducer = SystemActivityReducer()
        let processes = (1...500).map { SystemActivityProcessCounter(id: .init(pid: Int32($0), startSeconds: 1), name: "Worker", cpuNanoseconds: 0, sampledAt: 1, residentBytes: UInt64($0)) }
        let value = reducer.append(sample(1, processes: processes))
        #expect(value.topCPU.count == 20 && value.topMemory.count == 20)
        #expect(value.topMemory.first?.residentBytes == 500)
        #expect(value.readableProcesses == 500)
    }

    @Test func boundedRanksMatchAFullSortAcrossMissingRatesAndTies() {
        var reducer = SystemActivityReducer()
        let processes = (1...257).reversed()
        func counter(_ id: Int, time: Double, cpu: UInt64?) -> SystemActivityProcessCounter {
            .init(id: .init(pid: Int32(id), startSeconds: 1), name: "Owned process",
                  cpuNanoseconds: cpu, sampledAt: time, residentBytes: UInt64(id % 7))
        }
        _ = reducer.append(sample(1, processes: processes.map { counter($0, time: 1, cpu: 0) }))
        let current = processes.map { id in counter(id, time: 3, cpu: id % 9 == 0 ? nil : UInt64(id % 5) * 1_000_000_000) }
        let ranked = reducer.append(sample(3, processes: current))
        let memoryOrder = current.sorted {
            if $0.residentBytes != $1.residentBytes { return $0.residentBytes > $1.residentBytes }
            return $0.id.pid < $1.id.pid
        }
        let cpuOrder = memoryOrder.sorted {
            switch ($0.cpuNanoseconds, $1.cpuNanoseconds) {
            case (.some(let first), .some(let second)): return first > second
            case (.some, .none): return true
            default: return false
            }
        }
        #expect(ranked.topCPU.map(\.id) == cpuOrder.prefix(20).map(\.id))
        #expect(ranked.topMemory.map(\.id) == memoryOrder.prefix(20).map(\.id))
        #expect(ranked.topCPU.allSatisfy { $0.cpuPercent == 200 })
    }

    @Test func timebaseConversionUsesWideMultiplicationWithoutOverflow() {
        let arm = SystemActivityTimebase(numerator: 125, denominator: 3)
        #expect(arm.nanoseconds(4_800_000) == 200_000_000)
        let exact = SystemActivityTimebase(numerator: 2, denominator: 2)
        #expect(exact.nanoseconds(.max) == .max)
        #expect(SystemActivityTimebase(numerator: 2, denominator: 1).nanoseconds(.max) == nil)
    }
}
