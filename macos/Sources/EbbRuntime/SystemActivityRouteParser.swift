import Darwin

enum SystemActivityRouteParser {
    static func counters(in bytes: [UInt8], index: UInt16) -> SystemActivityIOCounters? {
        bytes.withUnsafeBytes { buffer in
            var offset = 0
            while offset < buffer.count {
                guard buffer.count - offset >= 4 else { return nil }
                let length = Int(buffer.loadUnaligned(fromByteOffset: offset, as: UInt16.self))
                guard length >= 4, length <= buffer.count - offset else { return nil }
                if buffer[offset + 2] == RTM_VERSION, buffer[offset + 3] == RTM_IFINFO2 {
                    let size = MemoryLayout<if_msghdr2>.size
                    guard length >= size else { return nil }
                    var message = if_msghdr2()
                    withUnsafeMutableBytes(of: &message) { target in
                        target.copyBytes(from: UnsafeRawBufferPointer(rebasing: buffer[offset..<(offset + size)]))
                    }
                    if message.ifm_index == index {
                        return SystemActivityIOCounters(read: message.ifm_data.ifi_ibytes, write: message.ifm_data.ifi_obytes)
                    }
                }
                offset += length
            }
            return nil
        }
    }
}
