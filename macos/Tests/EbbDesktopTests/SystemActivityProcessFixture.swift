import AppKit
import EbbRuntime
@testable import EbbDesktop

@MainActor
enum SystemActivityProcessFixture {
    static func rows(_ count: Int = 20, tick: Int = 0) -> [SystemActivityProcess] {
        (1...count).map { SystemActivityProcess(id: .init(pid: Int32($0), startSeconds: 1), name: "Worker \($0)", cpuPercent: Double($0 + tick), residentBytes: UInt64($0 + tick) * 1_048_576) }
    }
    static func mount(_ view: NSView, size: CGSize = CGSize(width: 852, height: 270)) -> NSWindow {
        view.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: view.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = view; window.layoutIfNeeded(); view.layoutSubtreeIfNeeded()
        return window
    }
    static func snapshot(longName: Bool = false) -> SystemActivitySnapshot {
        var reducer = SystemActivityReducer()
        let base = SystemActivityFixture.snapshot(120)
        let before = (1...24).map { SystemActivityProcessCounter(id: .init(pid: Int32($0), startSeconds: 1), name: longName && $0 == 24 ? String(repeating: "Archive 東京 Müşteri arşivi ", count: 12) : "Worker \($0)", cpuNanoseconds: 0, sampledAt: 118, residentBytes: UInt64($0) * 67_108_864) }
        let current = before.enumerated().map { index, process in SystemActivityProcessCounter(id: process.id, name: process.name, cpuNanoseconds: UInt64(25 - index) * 5_000_000, sampledAt: 120, residentBytes: process.residentBytes) }
        _ = reducer.append(.init(uptime: 118, logicalCPUs: 8, cpu: .init(user: 0, system: 0, idle: 0), memory: nil, disks: [1: .init(read: 0, write: 0)], network: .init(id: "en0", name: "Wi-Fi (en0)", counters: .init(read: 0, write: 0)), processes: before))
        return reducer.append(.init(capturedAt: base.capturedAt, uptime: 120, logicalCPUs: 8, cpu: .init(user: 20, system: 10, idle: 70), memory: base.memory, disks: [1: .init(read: 120_000_000, write: 750_000)], network: .init(id: "en0", name: "Wi-Fi (en0)", counters: .init(read: 4_000_000, write: 800_000)), processes: current, listedProcesses: 24))
    }
}
