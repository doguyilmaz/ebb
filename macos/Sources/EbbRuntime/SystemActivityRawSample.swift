import Foundation

public struct SystemActivityRawSample: Sendable, Equatable {
    public let capturedAt: Date
    public let uptime: Double
    public let logicalCPUs: Int
    public let cpu: SystemActivityCPUTicks?
    public let memory: SystemActivityMemory?
    public let disks: [UInt64: SystemActivityIOCounters]?
    public let network: SystemActivityNetworkCounter?
    public let processes: [SystemActivityProcessCounter]
    public let listedProcesses: Int
    public let processLimitHit: Bool
    public let processReadFailed: Bool
    public let collectionSeconds: Double

    public init(capturedAt: Date = Date(), uptime: Double, logicalCPUs: Int, cpu: SystemActivityCPUTicks?, memory: SystemActivityMemory?, disks: [UInt64: SystemActivityIOCounters]?, network: SystemActivityNetworkCounter?, processes: [SystemActivityProcessCounter] = [], listedProcesses: Int = 0, processLimitHit: Bool = false, processReadFailed: Bool = false, collectionSeconds: Double = 0) {
        self.capturedAt = capturedAt; self.uptime = uptime; self.logicalCPUs = logicalCPUs
        self.cpu = cpu; self.memory = memory; self.disks = disks; self.network = network
        self.processes = processes; self.listedProcesses = listedProcesses; self.processLimitHit = processLimitHit
        self.processReadFailed = processReadFailed; self.collectionSeconds = collectionSeconds
    }
}
