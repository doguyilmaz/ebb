import Foundation

public struct SystemActivityReducer: Sendable {
    private var previous: SystemActivityRawSample?
    public init() {}

    public mutating func reset() { previous = nil }

    public mutating func append(_ sample: SystemActivityRawSample) -> SystemActivitySnapshot {
        defer { previous = sample }
        let elapsed = previous.map { sample.uptime - $0.uptime } ?? 0
        let hasInterval = elapsed > 0 && elapsed <= 10
        let cpu = hasInterval ? sample.cpu.flatMap { ticks in previous?.cpu.flatMap { ticks.usage(since: $0) } } : nil
        let disk = hasInterval ? diskRate(sample.disks, previous: previous?.disks, elapsed: elapsed) : nil
        var network: SystemActivityRate?
        if hasInterval, let current = sample.network, let old = previous?.network, current.id == old.id {
            network = current.counters.rate(since: old.counters, elapsed: elapsed)
        }
        let oldProcesses = Dictionary((previous?.processes ?? []).map { ($0.id, $0) }, uniquingKeysWith: { _, newer in newer })
        var topCPU: [SystemActivityProcess] = [], topMemory: [SystemActivityProcess] = []
        topCPU.reserveCapacity(20); topMemory.reserveCapacity(20)
        for process in sample.processes {
            var percent: Double?
            if hasInterval, let old = oldProcesses[process.id], let currentCPU = process.cpuNanoseconds, let oldCPU = old.cpuNanoseconds, currentCPU >= oldCPU {
                let duration = process.sampledAt - old.sampledAt
                if duration > 0, duration <= 10 {
                    percent = min(Double(max(1, sample.logicalCPUs)) * 100, Double(currentCPU - oldCPU) / (duration * 1_000_000_000) * 100)
                }
            }
            let reading = SystemActivityProcess(id: process.id, name: process.name, cpuPercent: percent, residentBytes: process.residentBytes)
            Self.record(reading, in: &topCPU, rankedBy: Self.ranksHigherForCPU)
            Self.record(reading, in: &topMemory, rankedBy: Self.ranksHigherForMemory)
        }
        let hasReadings = sample.cpu != nil || sample.memory != nil || !(sample.disks?.isEmpty ?? true) || sample.network != nil || !sample.processes.isEmpty
        return SystemActivitySnapshot(capturedAt: sample.capturedAt, uptime: sample.uptime, logicalCPUs: sample.logicalCPUs, hasReadings: hasReadings, cpuCounterAvailable: sample.cpu != nil, diskCountersAvailable: !(sample.disks?.isEmpty ?? true), cpuUsage: cpu, memory: sample.memory, diskRate: disk, networkName: sample.network?.name, networkRate: network, topCPU: topCPU, topMemory: topMemory, readableProcesses: sample.processes.count, listedProcesses: sample.listedProcesses, processLimitHit: sample.processLimitHit, processReadFailed: sample.processReadFailed, collectionSeconds: sample.collectionSeconds)
    }

    private static func ranksHigherForCPU(_ lhs: SystemActivityProcess, _ rhs: SystemActivityProcess) -> Bool {
        if lhs.cpuPercent != rhs.cpuPercent { return (lhs.cpuPercent ?? -1) > (rhs.cpuPercent ?? -1) }
        return ranksHigherForMemory(lhs, rhs)
    }

    private static func ranksHigherForMemory(_ lhs: SystemActivityProcess, _ rhs: SystemActivityProcess) -> Bool {
        if lhs.residentBytes != rhs.residentBytes { return lhs.residentBytes > rhs.residentBytes }
        return lhs.id.pid < rhs.id.pid
    }

    private static func record(_ reading: SystemActivityProcess, in ranking: inout [SystemActivityProcess],
                               rankedBy precedes: (SystemActivityProcess, SystemActivityProcess) -> Bool) {
        if ranking.count == 20 {
            guard precedes(reading, ranking[19]) else { return }
            ranking.removeLast()
        }
        var lower = 0, upper = ranking.count
        while lower < upper {
            let middle = (lower + upper) / 2
            if precedes(reading, ranking[middle]) { upper = middle }
            else { lower = middle + 1 }
        }
        ranking.insert(reading, at: lower)
    }

    private func diskRate(_ current: [UInt64: SystemActivityIOCounters]?, previous: [UInt64: SystemActivityIOCounters]?, elapsed: Double) -> SystemActivityRate? {
        guard let current, let previous, !current.isEmpty, current.count == previous.count else { return nil }
        var read: Double = 0, write: Double = 0
        for (id, counters) in current {
            guard let old = previous[id], let rate = counters.rate(since: old, elapsed: elapsed) else { return nil }
            read += rate.read; write += rate.write
        }
        return SystemActivityRate(read: read, write: write)
    }
}
