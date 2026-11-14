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
        let processes = sample.processes.map { process -> SystemActivityProcess in
            var percent: Double?
            if hasInterval, let old = oldProcesses[process.id], let currentCPU = process.cpuNanoseconds, let oldCPU = old.cpuNanoseconds, currentCPU >= oldCPU {
                let duration = process.sampledAt - old.sampledAt
                if duration > 0, duration <= 10 {
                    percent = min(Double(max(1, sample.logicalCPUs)) * 100, Double(currentCPU - oldCPU) / (duration * 1_000_000_000) * 100)
                }
            }
            return SystemActivityProcess(id: process.id, name: process.name, cpuPercent: percent, residentBytes: process.residentBytes)
        }
        let topCPU = Array(processes.sorted {
            if $0.cpuPercent != $1.cpuPercent { return ($0.cpuPercent ?? -1) > ($1.cpuPercent ?? -1) }
            if $0.residentBytes != $1.residentBytes { return $0.residentBytes > $1.residentBytes }
            return $0.id.pid < $1.id.pid
        }.prefix(20))
        let topMemory = Array(processes.sorted {
            $0.residentBytes == $1.residentBytes ? $0.id.pid < $1.id.pid : $0.residentBytes > $1.residentBytes
        }.prefix(20))
        let hasReadings = sample.cpu != nil || sample.memory != nil || !(sample.disks?.isEmpty ?? true) || sample.network != nil || !processes.isEmpty
        return SystemActivitySnapshot(capturedAt: sample.capturedAt, uptime: sample.uptime, logicalCPUs: sample.logicalCPUs, hasReadings: hasReadings, cpuCounterAvailable: sample.cpu != nil, diskCountersAvailable: !(sample.disks?.isEmpty ?? true), cpuUsage: cpu, memory: sample.memory, diskRate: disk, networkName: sample.network?.name, networkRate: network, topCPU: topCPU, topMemory: topMemory, readableProcesses: processes.count, listedProcesses: sample.listedProcesses, processLimitHit: sample.processLimitHit, processReadFailed: sample.processReadFailed, collectionSeconds: sample.collectionSeconds)
    }

    private func diskRate(_ current: [UInt64: SystemActivityIOCounters]?, previous: [UInt64: SystemActivityIOCounters]?, elapsed: Double) -> SystemActivityRate? {
        guard let current, let previous, !current.isEmpty, current.keys.sorted() == previous.keys.sorted() else { return nil }
        var read: Double = 0, write: Double = 0
        for (id, counters) in current {
            guard let old = previous[id], let rate = counters.rate(since: old, elapsed: elapsed) else { return nil }
            read += rate.read; write += rate.write
        }
        return SystemActivityRate(read: read, write: write)
    }
}
