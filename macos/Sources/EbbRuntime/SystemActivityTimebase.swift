import Darwin

struct SystemActivityTimebase: Sendable {
    let numerator: UInt64
    let denominator: UInt64

    static func current() -> Self? {
        var translated: Int32 = 0, size = MemoryLayout<Int32>.size
        // Translated callers can receive a virtualized timebase while libproc
        // task counters use the host timebase. Keep CPU unknown in that mode.
        if sysctlbyname("sysctl.proc_translated", &translated, &size, nil, 0) == 0, translated == 1 { return nil }
        var info = mach_timebase_info_data_t()
        guard mach_timebase_info(&info) == KERN_SUCCESS, info.numer > 0, info.denom > 0 else { return nil }
        return Self(numerator: UInt64(info.numer), denominator: UInt64(info.denom))
    }

    func nanoseconds(_ ticks: UInt64) -> UInt64? {
        guard denominator > 0, numerator > 0 else { return nil }
        let product = ticks.multipliedFullWidth(by: numerator)
        guard product.high < denominator else { return nil }
        return denominator.dividingFullWidth(product).quotient
    }
}
