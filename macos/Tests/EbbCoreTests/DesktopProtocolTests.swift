import Foundation
import XCTest
@testable import EbbCore

final class DesktopProtocolTests: XCTestCase {
    func testEndpointBindsAnExactInstanceAndPreservesQueryEscapes() throws {
        let instance = String(repeating: "ab", count: 24)
        for invalid in ["", "../" + instance.dropFirst(3), instance.uppercased(), instance + "0"] {
            XCTAssertThrowsError(try DesktopEndpoint(instance: invalid, pid: 1))
        }
        XCTAssertThrowsError(try DesktopEndpoint(instance: instance, pid: -1))
        let endpoint = try DesktopEndpoint(instance: instance, pid: 1)
        let url = try XCTUnwrap(URL(string: "ebb://local/api/v1/directory?path=A%2BB%20%26%20C"))
        let frame = try endpoint.request(token: "fixture", method: "GET", url: url, body: nil)
        XCTAssertEqual(frame.prefix(4), Data("EBB1".utf8))
        XCTAssertEqual(frame.dropFirst(8), Data("fixture\nGET /api/v1/directory?path=A%2BB%20%26%20C\n".utf8))
        XCTAssertThrowsError(try endpoint.request(token: "fixture", method: "POST", url: url, body: Data(count: (1 << 20) + 1)))
    }

    func testDirectoryPreservesProtectionAndRejectsIncompleteFrames() throws {
        var bytes = Data()
        func append<T: FixedWidthInteger>(_ x: T) {
            withUnsafeBytes(of: x.littleEndian) { bytes.append(contentsOf: $0) }
        }
        func string(_ x: String) {
            append(UInt32(x.utf8.count))
            bytes.append(contentsOf: x.utf8)
        }
        string("/dir")
        append(UInt32(1))
        string("/dir/é")
        string("é")
        string("file")
        append(UInt64.max)
        append(UInt64(12))
        append(UInt32(1))
        append(Int64(-1))
        append(UInt32(1))
        string("item")
        string("note")
        string("rule")
        string("changed")
        bytes.append(7)
        let item = FileItem(path: "/dir/é", name: "é", kind: "file", alloc: .max, bytes: 12, files: 1,
                            modified: -1, findings: ["item"], note: "note", cloudProtected: true,
                            ruleProtection: "rule", readOnlyVolume: true, onlineOnly: true, recordedIssue: "changed")
        XCTAssertEqual(try DesktopListDecoder.decode(bytes, kind: 1, as: ChildrenResponse.self).items, [item])
        XCTAssertEqual(try DesktopListDecoder.decode(bytes, kind: 2, as: FilesResponse.self).items, [item])
        XCTAssertEqual(try DesktopListDecoder.decode(bytes, kind: 3, as: SearchResponse.self).items, [item])
        XCTAssertThrowsError(try DesktopListDecoder.decode(bytes, kind: 2, as: ChildrenResponse.self))
        let flags = bytes.count - 1
        for count: UInt64 in [8, 5, 3, 2] { append(count) }
        bytes.append(1)
        let result = try DesktopListDecoder.decode(bytes, kind: 4, as: DirectoryResponse.self)
        XCTAssertEqual(result, DirectoryResponse(path: "/dir", items: [item], total: 8, matched: 5,
                                                 truncated: true, unreadable: 3, changed: 2))
        for length in 0..<bytes.count {
            XCTAssertThrowsError(try DesktopListDecoder.decode(bytes.prefix(length), kind: 4, as: DirectoryResponse.self))
        }
        XCTAssertThrowsError(try DesktopListDecoder.decode(bytes + Data([0]), kind: 4, as: DirectoryResponse.self))
        bytes[flags] = 8
        XCTAssertThrowsError(try DesktopListDecoder.decode(bytes, kind: 4, as: DirectoryResponse.self))
        bytes[flags] = 7
        bytes[4] = 0xff
        XCTAssertThrowsError(try DesktopListDecoder.decode(bytes, kind: 4, as: DirectoryResponse.self))
    }
}
