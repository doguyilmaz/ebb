public enum SystemActivityMemoryPressure: UInt32, Sendable, Equatable {
    // The read-only kernel query returns Dispatch flags, not XNU's internal enum.
    case normal = 1
    case warning = 2
    case critical = 4
}
