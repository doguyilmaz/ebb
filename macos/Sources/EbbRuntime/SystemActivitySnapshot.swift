import Foundation

public struct SystemActivitySnapshot: Sendable, Equatable {
    public let capturedAt: Date
    public let uptime: Double
    public let logicalCPUs: Int
    public let hasReadings: Bool
    public let cpuCounterAvailable: Bool
    public let diskCountersAvailable: Bool
    public let cpuUsage: Double?
    public let memory: SystemActivityMemory?
    public let diskRate: SystemActivityRate?
    public let networkName: String?
    public let networkRate: SystemActivityRate?
    public let topCPU: [SystemActivityProcess]
    public let topMemory: [SystemActivityProcess]
    public let readableProcesses: Int
    public let listedProcesses: Int
    public let processLimitHit: Bool
    public let processReadFailed: Bool
    public let collectionSeconds: Double
}
