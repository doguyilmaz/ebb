import Darwin

extension SystemActivityMemoryPressure {
    public static func read() -> Self? {
        var level: UInt32 = 0
        var size = MemoryLayout<UInt32>.size
        guard sysctlbyname("kern.memorystatus_vm_pressure_level", &level, &size, nil, 0) == 0,
              size == MemoryLayout<UInt32>.size else { return nil }
        return Self(rawValue: level)
    }
}
