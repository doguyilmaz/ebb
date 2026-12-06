import Darwin
import Foundation

enum SystemActivityMachReader {
    static func read() -> (cpu: SystemActivityCPUTicks?, memory: SystemActivityMemory?) {
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        var cpu = host_cpu_load_info_data_t()
        var cpuCount = mach_msg_type_number_t(MemoryLayout.size(ofValue: cpu) / MemoryLayout<integer_t>.size)
        let cpuResult = withUnsafeMutablePointer(to: &cpu) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(cpuCount)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &cpuCount)
            }
        }
        let ticks = cpuResult == KERN_SUCCESS && cpuCount >= 4
            ? SystemActivityCPUTicks(user: cpu.cpu_ticks.0, system: cpu.cpu_ticks.1, idle: cpu.cpu_ticks.2, nice: cpu.cpu_ticks.3) : nil
        var vm = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: vm) / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &vm) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        let minimumBytes = (MemoryLayout<vm_statistics64_data_t>.offset(of: \.compressor_page_count) ?? Int.max - 4) + 4
        var pageSize: vm_size_t = 0
        guard result == KERN_SUCCESS, Int(count) * 4 >= minimumBytes,
              host_page_size(host, &pageSize) == KERN_SUCCESS else { return (ticks, nil) }
        let page = UInt64(pageSize)
        var swap = xsw_usage(), swapSize = MemoryLayout<xsw_usage>.size
        let hasSwap = sysctlbyname("vm.swapusage", &swap, &swapSize, nil, 0) == 0 && swapSize == MemoryLayout<xsw_usage>.size
        let memory = SystemActivityMemory(total: ProcessInfo.processInfo.physicalMemory,
            active: UInt64(vm.active_count) * page, wired: UInt64(vm.wire_count) * page,
            compressed: UInt64(vm.compressor_page_count) * page, inactive: UInt64(vm.inactive_count) * page,
            free: UInt64(vm.free_count) * page, swapUsed: hasSwap ? swap.xsu_used : nil,
            pressure: SystemActivityMemoryPressure.read())
        // Speculative pages are already included in free_count.
        return (ticks, memory)
    }
}
