import Darwin
import Foundation

enum SystemActivityProcessReader {
    static func read(limit: Int, budget: Double) throws -> (processes: [SystemActivityProcessCounter], listed: Int, limited: Bool, failed: Bool) {
        try Task.checkCancellation()
        let wanted = proc_listallpids(nil, 0)
        guard wanted > 0 else { return ([], 0, false, true) }
        let capacity = min(limit, Int(wanted) + 128)
        var ids = [pid_t](repeating: 0, count: capacity)
        let listed = ids.withUnsafeMutableBytes { proc_listallpids($0.baseAddress, Int32($0.count)) }
        guard listed > 0 else { return ([], 0, false, true) }
        let count = min(Int(listed), capacity)
        let pids = ids.prefix(count).filter { $0 > 0 }.sorted()
        let deadline = ProcessInfo.processInfo.systemUptime + budget
        var result: [SystemActivityProcessCounter] = []
        result.reserveCapacity(pids.count)
        var limited = count == capacity
        let timebase = SystemActivityTimebase.current()
        for (offset, pid) in pids.enumerated() {
            try Task.checkCancellation()
            if offset.isMultiple(of: 32), ProcessInfo.processInfo.systemUptime >= deadline { limited = true; break }
            var info = proc_taskallinfo()
            let size = MemoryLayout<proc_taskallinfo>.stride
            guard proc_pidinfo(pid, PROC_PIDTASKALLINFO, 0, &info, Int32(size)) == size else { continue }
            let name = withUnsafeBytes(of: info.pbsd.pbi_name) { bytes in String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self) }
            let command = withUnsafeBytes(of: info.pbsd.pbi_comm) { bytes in String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self) }
            let clean = (name.isEmpty ? command : name).components(separatedBy: .controlCharacters).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            let cpu = info.ptinfo.pti_total_user.addingReportingOverflow(info.ptinfo.pti_total_system)
            result.append(SystemActivityProcessCounter(id: SystemActivityProcessID(pid: pid, startSeconds: info.pbsd.pbi_start_tvsec, startMicroseconds: info.pbsd.pbi_start_tvusec), name: clean.isEmpty ? "Process \(pid)" : clean, cpuNanoseconds: cpu.overflow ? nil : timebase?.nanoseconds(cpu.partialValue), sampledAt: ProcessInfo.processInfo.systemUptime, residentBytes: info.ptinfo.pti_resident_size))
        }
        return (result, max(Int(wanted), pids.count), limited, false)
    }
}
