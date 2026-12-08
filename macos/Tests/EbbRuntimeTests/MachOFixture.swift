import EbbCore
import Foundation

enum MachOFixture {
    static func word(_ value: UInt64, bytes: Int, little: Bool) -> [UInt8] {
        (0..<bytes).map { UInt8(truncatingIfNeeded: value >> ((little ? $0 : bytes - 1 - $0) * 8)) }
    }
    static func thin(cpu: UInt32 = 0x0100_000c, subtype: UInt32 = 0, little: Bool = true, is64: Bool = true, fileType: UInt32 = 2) -> Data {
        var data = Data()
        for value in [is64 ? 0xfeed_facf : 0xfeed_face, cpu, subtype, fileType, 0, 0, 0] as [UInt32] {
            data.append(contentsOf: word(UInt64(value), bytes: 4, little: little))
        }
        if is64 { data.append(contentsOf: [0, 0, 0, 0]) }
        return data
    }
    static func fat(_ slices: [Data], wide: Bool = false, little: Bool = false) -> Data {
        let stride = wide ? 32 : 20, tableSize = 8 + slices.count * stride
        var table = Data(word(wide ? 0xcafe_babf : 0xcafe_babe, bytes: 4, little: little))
        table.append(contentsOf: word(UInt64(slices.count), bytes: 4, little: little))
        var payload = Data()
        for slice in slices {
            let nativeLittle = slice.first == 0xcf || slice.first == 0xce
            let cpuBytes = Array(slice[4..<8]), subtypeBytes = Array(slice[8..<12])
            table.append(contentsOf: nativeLittle == little ? cpuBytes : Array(cpuBytes.reversed()))
            table.append(contentsOf: nativeLittle == little ? subtypeBytes : Array(subtypeBytes.reversed()))
            table.append(contentsOf: word(UInt64(tableSize + payload.count), bytes: wide ? 8 : 4, little: little))
            table.append(contentsOf: word(UInt64(slice.count), bytes: wide ? 8 : 4, little: little))
            table.append(contentsOf: word(0, bytes: 4, little: little))
            if wide { table.append(contentsOf: word(0, bytes: 4, little: little)) }
            payload.append(slice)
        }
        table.append(payload)
        return table
    }
    static func app(_ root: URL, name: String = "Owned.app", data: Data = thin()) throws -> ApplicationMetadata {
        let path = root.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: path.appendingPathComponent("Contents/MacOS"), withIntermediateDirectories: true)
        let plist = ["CFBundleIdentifier": "test.ebb.architecture", "CFBundleExecutable": "Main", "CFBundleShortVersionString": "1.0.0"]
        try PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0).write(to: path.appendingPathComponent("Contents/Info.plist"))
        try data.write(to: path.appendingPathComponent("Contents/MacOS/Main"))
        return ApplicationMetadata(name: name, bundleId: "test.ebb.architecture", version: "1.0.0", path: path.path, executable: "Main")
    }
}
