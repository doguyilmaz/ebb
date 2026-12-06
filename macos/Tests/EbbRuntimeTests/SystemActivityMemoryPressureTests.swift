import Dispatch
import Testing
@testable import EbbRuntime

struct SystemActivityMemoryPressureTests {
    @Test func pressureUsesTheSDKDispatchFlagsAndRejectsUnknownValues() {
        #expect(UInt(SystemActivityMemoryPressure.normal.rawValue) == DispatchSource.MemoryPressureEvent.normal.rawValue)
        #expect(UInt(SystemActivityMemoryPressure.warning.rawValue) == DispatchSource.MemoryPressureEvent.warning.rawValue)
        #expect(UInt(SystemActivityMemoryPressure.critical.rawValue) == DispatchSource.MemoryPressureEvent.critical.rawValue)
        for raw in [UInt32(0), 3, 5, 6, 7, .max] { #expect(SystemActivityMemoryPressure(rawValue: raw) == nil) }
    }

    @Test func pressureIsIndependentOfUsageAndUnavailableDoesNotInheritThePreviousState() {
        var reducer = SystemActivityReducer()
        let full = SystemActivityMemory(total: 100, active: 99, wired: 0, compressed: 0, inactive: 0, free: 1, pressure: .normal)
        let normal = reducer.append(.init(uptime: 1, logicalCPUs: 8, cpu: nil, memory: full, disks: nil, network: nil))
        #expect(normal.memory?.inUse == 99 && normal.memory?.pressure == .normal)
        let lowUse = SystemActivityMemory(total: 100, active: 1, wired: 0, compressed: 0, inactive: 0, free: 99, pressure: .critical)
        let highPressure = reducer.append(.init(uptime: 3, logicalCPUs: 8, cpu: nil, memory: lowUse, disks: nil, network: nil))
        #expect(highPressure.memory?.inUse == 1 && highPressure.memory?.pressure == .critical)
        let unknown = SystemActivityMemory(total: 100, active: 1, wired: 0, compressed: 0, inactive: 0, free: 99)
        let unavailable = reducer.append(.init(uptime: 5, logicalCPUs: 8, cpu: nil, memory: unknown, disks: nil, network: nil))
        #expect(unavailable.memory?.pressure == nil)
        #expect(unavailable.memory?.inUse == 1 && unavailable.hasReadings)
    }
}
