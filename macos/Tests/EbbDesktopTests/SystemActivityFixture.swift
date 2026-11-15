import EbbRuntime
import Foundation

enum SystemActivityFixture {
    static func snapshot(_ time: Double = 4, cpuOnly: Bool = false, unavailable: Bool = false, longName: Bool = false, pressure: SystemActivityMemoryPressure? = .normal) -> SystemActivitySnapshot {
        var reducer = SystemActivityReducer()
        let cpu = SystemActivityCPUTicks(user: 100, system: 100, idle: 800)
        let memory = SystemActivityMemory(total: 17_179_869_184, active: 5_368_709_120, wired: 2_147_483_648, compressed: 1_073_741_824, inactive: 4_294_967_296, free: 4_294_967_296, swapUsed: 536_870_912, pressure: pressure)
        let processes = (1...24).map { index in
            SystemActivityProcessCounter(id: .init(pid: Int32(index), startSeconds: 1), name: index == 24 && longName ? String(repeating: "Archive Studio Müşteri arşivi 東京 ", count: 12) : "Archive Worker \(index)", cpuNanoseconds: 0, sampledAt: time - 2, residentBytes: UInt64(index) * 67_108_864)
        }
        let current = processes.enumerated().map { index, process in
            SystemActivityProcessCounter(id: process.id, name: process.name, cpuNanoseconds: UInt64(index + 1) * 5_000_000, sampledAt: time, residentBytes: process.residentBytes)
        }
        _ = reducer.append(.init(uptime: time - 2, logicalCPUs: 8, cpu: cpu, memory: nil, disks: [1: .init(read: 0, write: 0)], network: .init(id: "en0:1", name: "Wi-Fi (en0)", counters: .init(read: 0, write: 0)), processes: processes))
        if unavailable { return reducer.append(.init(uptime: time, logicalCPUs: 8, cpu: nil, memory: nil, disks: nil, network: nil, processes: [])) }
        if cpuOnly { return reducer.append(.init(uptime: time, logicalCPUs: 8, cpu: cpu, memory: nil, disks: nil, network: nil, processes: [])) }
        return reducer.append(.init(capturedAt: Date(timeIntervalSince1970: 1_794_650_000 + time), uptime: time, logicalCPUs: 8,
            cpu: .init(user: 180, system: 140, idle: 1080), memory: memory,
            disks: [1: .init(read: UInt64(time * 1_000_000), write: 750_000)],
            network: .init(id: "en0:1", name: "Wi-Fi (en0)", counters: .init(read: 4_000_000, write: 800_000)),
            processes: current, listedProcesses: 30))
    }
}
