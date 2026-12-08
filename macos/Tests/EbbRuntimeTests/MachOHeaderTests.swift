import Foundation
import XCTest
@testable import EbbRuntime

final class MachOHeaderTests: XCTestCase {
    private func parse(_ data: Data) throws -> ApplicationArchitectureReport {
        try MachOHeaderReader.read(size: UInt64(data.count)) { offset, count in
            guard offset <= data.count, count <= data.count - Int(offset) else { throw ApplicationArchitectureError.malformed }
            return data.subdata(in: Int(offset)..<(Int(offset) + count))
        }
    }
    func testEveryByteOrderThinWidthAndFatTableWidth() throws {
        for little in [true, false] {
            let arm = MachOFixture.thin(subtype: 2, little: little)
            let intel = MachOFixture.thin(cpu: 0x0100_0007, subtype: 8, little: !little)
            let old = MachOFixture.thin(cpu: 7, subtype: 3, little: little, is64: false)
            XCTAssertEqual(try parse(old).architectures.first?.name, "i386")
            XCTAssertEqual(try parse(arm).architectures.first?.name, "arm64e")
            for wide in [true, false] {
                let report = try parse(MachOFixture.fat([arm, intel, old], wide: wide, little: little))
                XCTAssertTrue(report.isUniversal)
                XCTAssertEqual(report.architectures.map(\.name), ["arm64e", "x86_64h", "i386"])
                XCTAssertEqual(report.architectures.map(\.family), ["Apple silicon", "Intel", "Intel (32-bit)"])
            }
        }
    }
    func testRejectsBoundsOverflowOverlapDuplicatesWrongCPUAlignmentAndReservedData() throws {
        let arm = MachOFixture.thin(), intel = MachOFixture.thin(cpu: 0x0100_0007, subtype: 3)
        let valid = MachOFixture.fat([arm, intel], wide: true)
        var variants = [Data(), Data([0xca, 0xfe, 0xba, 0xbf]), Data(valid.prefix(39)), MachOFixture.fat([arm, arm]), MachOFixture.fat([])]
        func altered(_ offset: Int, _ value: UInt64, _ count: Int) -> Data {
            var result = valid; result.replaceSubrange(offset..<offset+count, with: MachOFixture.word(value, bytes: count, little: false)); return result
        }
        variants += [altered(4, 65, 4), altered(16, .max, 8), altered(24, .max, 8), altered(16, 0, 8), altered(24, 64, 8), altered(48, 72, 8), altered(8, 7, 4), altered(12, 123, 4), altered(32, 64, 4), altered(32, 8, 4), altered(36, 1, 4)]
        var commands = arm
        commands.replaceSubrange(16..<20, with: MachOFixture.word(1, bytes: 4, little: true))
        variants.append(commands)
        var tooLong = arm
        tooLong.replaceSubrange(20..<24, with: MachOFixture.word(UInt64(UInt32.max), bytes: 4, little: true))
        variants.append(tooLong)
        for (index, data) in variants.enumerated() { XCTAssertThrowsError(try parse(data), "Malformed case \(index)") }
    }
    func testHugeSparseFileReadsOnlyBoundedHeadersAndPreservesUnknownCPU() throws {
        let size: UInt64 = 1 << 42
        let header = MachOFixture.thin(cpu: 0x0100_1234, subtype: 42)
        var requested = 0
        let report = try MachOHeaderReader.read(size: size) { offset, count in
            requested += count; XCTAssertEqual(offset, 0); XCTAssertLessThanOrEqual(count, 32)
            return Data(header.prefix(count))
        }
        XCTAssertLessThanOrEqual(requested, 40)
        XCTAssertEqual(report.executableBytes, size)
        XCTAssertEqual(report.architectures.first?.family, "Other architecture")
        XCTAssertEqual(report.architectures.first?.size, size)
        XCTAssertFalse(report.isUniversal)
        let many = (0..<64).map { MachOFixture.thin(subtype: UInt32($0)) }
        let data = MachOFixture.fat(many, wide: true)
        requested = 0
        let result = try MachOHeaderReader.read(size: UInt64(data.count)) { offset, count in
            requested += count
            return data.subdata(in: Int(offset)..<Int(offset)+count)
        }
        XCTAssertEqual(result.architectures.count, 64)
        XCTAssertLessThanOrEqual(requested, 4_400)
    }
    func testTruncationAtEveryHeaderByteIsRejectedWithoutAnOutOfBoundsRead() throws {
        let data = MachOFixture.fat([MachOFixture.thin(), MachOFixture.thin(cpu: 0x0100_0007, subtype: 3)])
        for count in 0..<data.count { XCTAssertThrowsError(try parse(Data(data.prefix(count)))) }
    }
}
