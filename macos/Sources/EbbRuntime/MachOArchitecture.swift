import Foundation

/// Header metadata only; not a signature, compatibility or removal verdict.
public struct MachOArchitecture: Equatable, Sendable {
    public let cpuType: UInt32
    public let cpuSubtype: UInt32
    public let fileType: UInt32
    public let offset: UInt64
    public let size: UInt64

    public init(cpuType: UInt32, cpuSubtype: UInt32, fileType: UInt32, offset: UInt64, size: UInt64) {
        self.cpuType = cpuType; self.cpuSubtype = cpuSubtype; self.fileType = fileType
        self.offset = offset; self.size = size
    }

    public var name: String {
        switch (cpuType, cpuSubtype & 0x00ff_ffff) {
        case (0x0100_000c, 0): "arm64"
        case (0x0100_000c, 1): "arm64v8"
        case (0x0100_000c, 2): "arm64e"
        case (0x0100_0007, 3): "x86_64"
        case (0x0100_0007, 8): "x86_64h"
        case (7, 3): "i386"
        default: "CPU \(cpuType) / \(cpuSubtype)"
        }
    }

    public var family: String {
        switch cpuType {
        case 0x0100_000c: "Apple silicon"
        case 0x0100_0007: "Intel"
        case 7: "Intel (32-bit)"
        default: "Other architecture"
        }
    }
}
