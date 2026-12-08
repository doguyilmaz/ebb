import Foundation
import XCTest
@testable import EbbCore

final class SSEParserTests: XCTestCase {
    func testMultilineAndEmptyDataKeepTheirMeaningAfterTheParserResets() throws {
        var parser = SSEParser()
        _ = try parser.consume(": heartbeat"); _ = try parser.consume("event: first")
        _ = try parser.consume("data: one"); _ = try parser.consume("data:"); _ = try parser.consume("data: 東京")
        let first = try XCTUnwrap(parser.consume(""))
        _ = try parser.consume("data"); let empty = try XCTUnwrap(parser.finish())
        XCTAssertEqual(first, EbbEvent(name: "first", data: Data("one\n\n東京".utf8)))
        XCTAssertEqual(empty, EbbEvent(name: "message", data: Data()))
        XCTAssertNil(try parser.finish())
        XCTAssertEqual(first.data, Data("one\n\n東京".utf8))
    }

    func testManySmallDataLinesCannotEvadeTheCombinedByteLimit() throws {
        var parser = SSEParser(maximumBytes: 32)
        _ = try parser.consume("event: x")
        for _ in 0..<16 { _ = try parser.consume("data: a") }
        XCTAssertThrowsError(try parser.consume("data: a")) { XCTAssertNotNil($0 as? EbbClientError) }
    }

    func testTheLimitCountsUTF8AndTheEventNameAndResetsBetweenEvents() throws {
        var parser = SSEParser(maximumBytes: 7)
        _ = try parser.consume("event: x"); _ = try parser.consume("data: 東京")
        XCTAssertEqual(try parser.finish()?.data.count, 6)
        _ = try parser.consume("event: xx")
        XCTAssertThrowsError(try parser.consume("data: 東京"))
        var another = SSEParser(maximumBytes: 7)
        _ = try another.consume("event: x"); _ = try another.consume("data: 123456")
        XCTAssertThrowsError(try another.consume("event: longer"))
    }
}
