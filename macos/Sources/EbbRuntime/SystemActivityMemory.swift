public struct SystemActivityMemory: Sendable, Equatable {
    public let total: UInt64
    public let active: UInt64
    public let wired: UInt64
    public let compressed: UInt64
    public let inactive: UInt64
    public let free: UInt64
    public let swapUsed: UInt64?
    public let pressure: SystemActivityMemoryPressure?

    public var inUse: UInt64 {
        let first = active.addingReportingOverflow(wired)
        let second = first.partialValue.addingReportingOverflow(compressed)
        return min(total, first.overflow || second.overflow ? .max : second.partialValue)
    }

    public init(total: UInt64, active: UInt64, wired: UInt64, compressed: UInt64, inactive: UInt64, free: UInt64, swapUsed: UInt64? = nil, pressure: SystemActivityMemoryPressure? = nil) {
        self.total = total; self.active = active; self.wired = wired; self.compressed = compressed
        self.inactive = inactive; self.free = free; self.swapUsed = swapUsed; self.pressure = pressure
    }
}
