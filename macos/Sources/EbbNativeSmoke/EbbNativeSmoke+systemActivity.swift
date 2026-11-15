import Darwin
import EbbRuntime
import Foundation

extension EbbNativeSmoke {
    static func checkSystemActivity() async throws {
        let reader = SystemActivityReader()
        let first = try await reader.read()
        guard let ownBefore = first.processes.first(where: { $0.id.pid == getpid() })?.cpuNanoseconds else {
            throw failure("Native process CPU is unavailable for the smoke process")
        }
        var usageBefore = rusage(), usageAfter = rusage()
        try check(getrusage(RUSAGE_SELF, &usageBefore) == 0, "getrusage before load failed")
        let deadline = ProcessInfo.processInfo.systemUptime + 0.25
        var checksum: UInt64 = 1
        while ProcessInfo.processInfo.systemUptime < deadline {
            for _ in 0..<10_000 { checksum = checksum &* 6_364_136_223_846_793_005 &+ 1 }
        }
        try check(getrusage(RUSAGE_SELF, &usageAfter) == 0, "getrusage after load failed")
        let second = try await reader.read()
        guard let ownAfter = second.processes.first(where: { $0.id.pid == getpid() })?.cpuNanoseconds, ownAfter >= ownBefore else {
            throw failure("The native process counter disappeared or decreased")
        }
        let expected = cpuSeconds(usageAfter) - cpuSeconds(usageBefore)
        let actual = Double(ownAfter - ownBefore) / 1_000_000_000
        try check(expected > 0.05 && actual / expected > 0.75 && actual / expected < 1.3, "Native CPU units disagree with getrusage")
        var reducer = SystemActivityReducer()
        let baseline = reducer.append(first)
        let measured = reducer.append(second)
        try check(baseline.cpuUsage == nil && baseline.diskRate == nil && baseline.networkRate == nil, "A baseline invented a rate")
        try check(measured.cpuUsage.map { (0...1).contains($0) } == true, "Host CPU delta is missing or outside range")
        try check((measured.memory?.total ?? 0) > 0 && (measured.memory?.inUse ?? .max) <= (measured.memory?.total ?? 0), "Native memory reading is invalid")
        try check(measured.readableProcesses > 0 && measured.topCPU.count <= 20 && measured.topMemory.count <= 20, "Process ranking is empty or unbounded")

        for _ in 0..<5 { _ = try await reader.sample() }
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        var refsBefore: mach_port_urefs_t = 0, refsAfter: mach_port_urefs_t = 0
        try check(mach_port_get_refs(mach_task_self_, host, MACH_PORT_RIGHT_SEND, &refsBefore) == KERN_SUCCESS, "Cannot read host send rights")
        let portsBefore = try SystemActivityResourceProbe.portCount()
        let descriptorsBefore = try FileManager.default.contentsOfDirectory(atPath: "/dev/fd").count
        var durations: [Double] = []
        for _ in 0..<200 {
            let start = ProcessInfo.processInfo.systemUptime
            _ = try await reader.sample()
            durations.append(ProcessInfo.processInfo.systemUptime - start)
        }
        let descriptorsAfter = try FileManager.default.contentsOfDirectory(atPath: "/dev/fd").count
        let portsAfter = try SystemActivityResourceProbe.portCount()
        try check(mach_port_get_refs(mach_task_self_, host, MACH_PORT_RIGHT_SEND, &refsAfter) == KERN_SUCCESS, "Cannot re-read host send rights")
        try check(refsBefore == refsAfter, "Repeated sampling leaked host send references")
        try check(descriptorsAfter <= descriptorsBefore + 2, "Repeated sampling grew file descriptors")
        try check(portsAfter <= portsBefore + 8, "Repeated sampling grew Mach port names unexpectedly")
        durations.sort()
        let pressure: Any = if let value = measured.memory?.pressure { Int(value.rawValue) } else { NSNull() }
        let report: [String: Any] = [
            "readOnly": true, "samples": durations.count, "nativeCPUToGetrusageRatio": actual / expected,
            "nativeCPUSeconds": actual, "getrusageCPUSeconds": expected, "checksum": String(checksum),
            "cpuAvailable": measured.cpuUsage != nil, "memoryAvailable": measured.memory != nil,
            "memoryPressureFlag": pressure,
            "diskRateAvailable": measured.diskRate != nil, "networkRateAvailable": measured.networkRate != nil,
            "readableProcesses": measured.readableProcesses, "listedProcesses": measured.listedProcesses,
            "processCollectionLimited": measured.processLimitHit,
            "medianReadMilliseconds": durations[durations.count / 2] * 1000,
            "p95ReadMilliseconds": durations[Int(Double(durations.count - 1) * 0.95)] * 1000,
            "maxReadMilliseconds": (durations.last ?? 0) * 1000,
            "hostSendReferencesBefore": refsBefore, "hostSendReferencesAfter": refsAfter,
            "portNamesBefore": portsBefore, "portNamesAfter": portsAfter,
            "fileDescriptorsBefore": descriptorsBefore, "fileDescriptorsAfter": descriptorsAfter,
            "scope": "Native release reader on this host; not a whole-app leak or FPS proof"
        ]
        let data = try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
        FileHandle.standardOutput.write(data + Data("\n".utf8))
    }

    private static func cpuSeconds(_ usage: rusage) -> Double {
        Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec) + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1_000_000
    }
}
