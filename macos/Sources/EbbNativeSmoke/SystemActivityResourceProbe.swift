import Darwin

enum SystemActivityResourceProbe {
    static func portCount() throws -> Int {
        var names: mach_port_name_array_t?, types: mach_port_type_array_t?
        var nameCount: mach_msg_type_number_t = 0, typeCount: mach_msg_type_number_t = 0
        let result = mach_port_names(mach_task_self_, &names, &nameCount, &types, &typeCount)
        defer {
            if let names { vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: names)), vm_size_t(nameCount) * vm_size_t(MemoryLayout<mach_port_name_t>.stride)) }
            if let types { vm_deallocate(mach_task_self_, vm_address_t(UInt(bitPattern: types)), vm_size_t(typeCount) * vm_size_t(MemoryLayout<mach_port_type_t>.stride)) }
        }
        try EbbNativeSmoke.check(result == KERN_SUCCESS, "Cannot count Mach port names")
        return Int(nameCount)
    }
}
