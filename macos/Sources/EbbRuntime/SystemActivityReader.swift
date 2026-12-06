import Foundation

public actor SystemActivityReader {
    private let processLimit: Int
    private let processBudget: Double
    private var networkNames: [String: String] = [:]
    private var reducer = SystemActivityReducer()

    public init(processLimit: Int = 16_384, processBudget: Double = 0.25) {
        self.processLimit = min(65_536, max(1, processLimit))
        self.processBudget = processBudget.isFinite ? min(1, max(0.01, processBudget)) : 0.25
    }

    public func read() throws -> SystemActivityRawSample {
        try Task.checkCancellation()
        let start = ProcessInfo.processInfo.systemUptime
        let mach = SystemActivityMachReader.read()
        let disks = try SystemActivityDiskReader.read()
        try Task.checkCancellation()
        let network = SystemActivityNetworkReader.read(names: &networkNames)
        let processes = try SystemActivityProcessReader.read(limit: processLimit, budget: processBudget)
        try Task.checkCancellation()
        return SystemActivityRawSample(capturedAt: Date(), uptime: start, logicalCPUs: ProcessInfo.processInfo.processorCount,
            cpu: mach.cpu, memory: mach.memory, disks: disks, network: network, processes: processes.processes,
            listedProcesses: processes.listed, processLimitHit: processes.limited, processReadFailed: processes.failed,
            collectionSeconds: ProcessInfo.processInfo.systemUptime - start)
    }

    public func sample(reset: Bool = false) throws -> SystemActivitySnapshot {
        try Task.checkCancellation()
        if reset { reducer.reset() }
        return reducer.append(try read())
    }
}
