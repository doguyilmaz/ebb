import Darwin
import EbbRuntime
import Foundation

extension EbbNativeSmoke {
    static func checkMemoryPressure() throws {
        var matched = 0, unavailable = 0, changed = 0
        for _ in 0..<100 {
            let before = pressureFlag(), reading = SystemActivityMemoryPressure.read(), after = pressureFlag()
            guard before == after else { changed += 1; continue }
            let expected = before.flatMap(SystemActivityMemoryPressure.init(rawValue:))
            try check(reading == expected, "Native pressure disagrees with a stable bracketed kernel query")
            if expected == nil { unavailable += 1 } else { matched += 1 }
        }
        var durations: [Double] = []; durations.reserveCapacity(10_000)
        var observed: [String: Int] = [:]
        for _ in 0..<10_000 {
            let start = ProcessInfo.processInfo.systemUptime
            let pressure = SystemActivityMemoryPressure.read()
            durations.append(ProcessInfo.processInfo.systemUptime - start)
            // Consume every result outside its timing window.
            observed[pressure.map { String($0.rawValue) } ?? "unavailable", default: 0] += 1
        }
        durations.sort()
        let lastPressure: Any = if let pressure = SystemActivityMemoryPressure.read() { Int(pressure.rawValue) } else { NSNull() }
        let report: [String: Any] = [
            "readOnly": true, "samples": durations.count, "stableBracketAgreements": matched,
            "observedPressureFlags": observed,
            "unavailableBrackets": unavailable, "changedBrackets": changed,
            "lastPressureFlag": lastPressure,
            "medianReadMicroseconds": durations[durations.count / 2] * 1_000_000,
            "p95ReadMicroseconds": durations[Int(Double(durations.count - 1) * 0.95)] * 1_000_000,
            "maxReadMicroseconds": (durations.last ?? 0) * 1_000_000,
            "scope": "Native synchronous read on this host, including measurement overhead; no induced pressure or memory clearing"
        ]
        FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) + Data("\n".utf8))
    }
    private static func pressureFlag() -> UInt32? {
        var flag: UInt32 = 0, size = MemoryLayout<UInt32>.size
        guard sysctlbyname("kern.memorystatus_vm_pressure_level", &flag, &size, nil, 0) == 0, size == MemoryLayout<UInt32>.size else { return nil }
        return flag
    }
}
