import Foundation

/// At most 64 slice headers plus a 2,056-byte fat table. No load-command walk,
/// executable pages, mappings, child processes or allocations based on file size.
enum MachOHeaderReader {
    static func read(size: UInt64, bytes: (UInt64, Int) throws -> Data) throws -> ApplicationArchitectureReport {
        guard size >= 4 else { throw ApplicationArchitectureError.malformed }
        let magic = try bytes(0, 4)
        let kind = try word(magic, 0, count: 4, little: false)
        let fat64 = kind == 0xcafe_babf || kind == 0xbfba_feca
        let fat = fat64 || kind == 0xcafe_babe || kind == 0xbeba_feca
        if !fat {
            return try ApplicationArchitectureReport(executableBytes: size, architectures: [thin(offset: 0, size: size, bytes: bytes)])
        }
        guard size >= 8 else { throw ApplicationArchitectureError.malformed }
        let little = kind == 0xbeba_feca || kind == 0xbfba_feca
        let count = try word(bytes(0, 8), 4, count: 4, little: little)
        guard count > 0, count <= 64 else { throw ApplicationArchitectureError.malformed }
        let stride = fat64 ? 32 : 20, tableSize = 8 + Int(count) * stride
        guard UInt64(tableSize) <= size else { throw ApplicationArchitectureError.malformed }
        let table = try bytes(0, tableSize)
        var slices: [MachOArchitecture] = []
        for index in 0..<Int(count) {
            try Task.checkCancellation()
            let start = 8 + index * stride
            let cpu = UInt32(try word(table, start, count: 4, little: little))
            let subtype = UInt32(try word(table, start + 4, count: 4, little: little))
            let offset = try word(table, start + 8, count: fat64 ? 8 : 4, little: little)
            let length = try word(table, start + (fat64 ? 16 : 12), count: fat64 ? 8 : 4, little: little)
            let alignment = try word(table, start + (fat64 ? 24 : 16), count: 4, little: little)
            guard alignment <= (fat64 ? 63 : 31), offset >= UInt64(tableSize),
                  offset <= size, length >= 28, length <= size - offset,
                  offset % (UInt64(1) << alignment) == 0,
                  !slices.contains(where: { $0.cpuType == cpu && $0.cpuSubtype == subtype }) else { throw ApplicationArchitectureError.malformed }
            if fat64, try word(table, start + 28, count: 4, little: little) != 0 { throw ApplicationArchitectureError.malformed }
            let slice = try thin(offset: offset, size: length, bytes: bytes)
            guard slice.cpuType == cpu, slice.cpuSubtype == subtype else { throw ApplicationArchitectureError.malformed }
            slices.append(slice)
        }
        let ordered = slices.sorted { $0.offset < $1.offset }
        for index in 1..<ordered.count {
            guard ordered[index - 1].size <= ordered[index].offset - ordered[index - 1].offset else { throw ApplicationArchitectureError.malformed }
        }
        return ApplicationArchitectureReport(executableBytes: size, architectures: slices)
    }

    private static func thin(offset: UInt64, size: UInt64, bytes: (UInt64, Int) throws -> Data) throws -> MachOArchitecture {
        let magic = try word(bytes(offset, 4), 0, count: 4, little: false)
        let is64 = magic == 0xfeed_facf || magic == 0xcffa_edfe
        guard is64 || magic == 0xfeed_face || magic == 0xcefa_edfe else { throw ApplicationArchitectureError.unsupported }
        let little = magic == 0xcefa_edfe || magic == 0xcffa_edfe
        let headerSize = is64 ? 32 : 28
        guard size >= UInt64(headerSize) else { throw ApplicationArchitectureError.malformed }
        let header = try bytes(offset, headerSize)
        let cpu = UInt32(try word(header, 4, count: 4, little: little))
        let subtype = UInt32(try word(header, 8, count: 4, little: little))
        let fileType = UInt32(try word(header, 12, count: 4, little: little))
        let commands = try word(header, 16, count: 4, little: little)
        let commandBytes = try word(header, 20, count: 4, little: little)
        guard commandBytes <= size - UInt64(headerSize), commands <= commandBytes / 8,
              (cpu & 0x0300_0000 != 0) == is64 else { throw ApplicationArchitectureError.malformed }
        return MachOArchitecture(cpuType: cpu, cpuSubtype: subtype, fileType: fileType, offset: offset, size: size)
    }

    private static func word(_ data: Data, _ start: Int, count: Int, little: Bool) throws -> UInt64 {
        guard start >= 0, count <= data.count, start <= data.count - count else { throw ApplicationArchitectureError.malformed }
        var result: UInt64 = 0
        for index in 0..<count {
            let shift = (little ? index : count - 1 - index) * 8
            result |= UInt64(data[data.startIndex + start + index]) << shift
        }
        return result
    }
}
