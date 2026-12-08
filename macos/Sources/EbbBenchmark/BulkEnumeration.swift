import CEbbFilesystem
import Darwin
import Foundation

// Measurement candidate only: metadata enumeration, not a replacement for the
// service's tree, clone accounting, detectors, persistence or cleanup guard.
final class BulkEnumeration {
    private let capacity = 256 << 10
    private let entries = UnsafeMutablePointer<ebb_entry>.allocate(capacity: 8192)
    private let attrs = UnsafeMutablePointer<CChar>.allocate(capacity: 256 << 10)
    private let names = UnsafeMutablePointer<CChar>.allocate(capacity: 256 << 10)
    private var wantClones: Int32 = 1

    deinit { entries.deallocate(); attrs.deallocate(); names.deallocate() }

    func scan(root: String) throws -> EnumerationTotals {
        var total = EnumerationTotals()
        var pending = [root]
        while let path = pending.popLast() {
            let fd = open(path, O_RDONLY | O_DIRECTORY | O_CLOEXEC | 0x20000000)
            guard fd >= 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno), userInfo: [NSFilePathErrorKey: path]) }
            defer { close(fd) }
            while true {
                var used = 0
                let count = ebb_bulk(fd, attrs, capacity, entries, 8192, names, capacity, &used, wantClones)
                if count == -EINVAL && wantClones == 1 { wantClones = 0; continue }
                guard count >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: -count) ?? .EIO) }
                if count == 0 { break }
                for index in 0..<Int(count) {
                    let entry = entries[index]
                    if entry.err != 0 { total.problems += 1; continue }
                    switch entry.kind {
                    case 0:
                        total.dirs += 1
                        if entry.mount == 0 {
                            let bytes = UnsafeBufferPointer(start: UnsafeRawPointer(names.advanced(by: Int(entry.name_off))).assumingMemoryBound(to: UInt8.self), count: Int(entry.name_len))
                            pending.append(path + "/" + String(decoding: bytes, as: UTF8.self))
                        }
                    case 1:
                        total.digest ^= entry.ino ^ (entry.alloc &* 17) ^ (entry.logical &* 31) ^ UInt64(bitPattern: entry.mtime) ^ UInt64(entry.nlink)
                        total.files += 1
                        total.alloc += entry.alloc
                        total.logical += entry.logical
                    case 2: total.links += 1
                    default: total.other += 1
                    }
                }
            }
        }
        return total
    }
}
