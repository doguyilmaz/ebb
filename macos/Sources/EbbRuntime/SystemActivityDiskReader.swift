import Foundation
import IOKit

enum SystemActivityDiskReader {
    static func read() throws -> [UInt64: SystemActivityIOCounters]? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"), &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        var result: [UInt64: SystemActivityIOCounters] = [:]
        var inspected = 0
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            try Task.checkCancellation()
            inspected += 1
            guard inspected <= 256 else { return nil }
            var id: UInt64 = 0
            guard IORegistryEntryGetRegistryEntryID(service, &id) == KERN_SUCCESS,
                  let stats = IORegistryEntryCreateCFProperty(service, "Statistics" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? [String: Any],
                  let read = stats["Bytes (Read)"] as? NSNumber, let write = stats["Bytes (Write)"] as? NSNumber else { continue }
            result[id] = SystemActivityIOCounters(read: read.uint64Value, write: write.uint64Value)
        }
        return result.isEmpty ? nil : result
    }
}
