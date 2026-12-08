import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class DiskFormatTests: XCTestCase {
    func testUnsignedSizesDoNotPlateauAtTheSignedBoundary() throws {
        let parser = NumberFormatter()
        parser.numberStyle = .decimal
        let boundary = UInt64(Int64.max)
        let cases: [(UInt64, Double)] = [
            (boundary, 9.22), (boundary + 1, 9.22),
            (10_000_000_000_000_000_000, 10),
            (15_000_000_000_000_000_000, 15), (.max, 18.45),
        ]
        for (bytes, exabytes) in cases {
            let number = DiskFormat.byteNumber(bytes)
            XCTAssertEqual(try XCTUnwrap(parser.number(from: number)).doubleValue, exabytes, accuracy: 0.005)
            XCTAssertEqual(DiskFormat.byteUnit(bytes), DiskFormat.byteUnit(boundary))
            XCTAssertEqual(DiskFormat.bytes(bytes), number + " " + DiskFormat.byteUnit(bytes))
        }
        XCTAssertNotEqual(DiskFormat.bytes(UInt64.max), DiskFormat.bytes(Int64.max))
    }

    func testOrdinaryAndSignedSizesKeepFoundationFormatting() {
        XCTAssertEqual(DiskFormat.bytes(0), "0 B")
        XCTAssertEqual(DiskFormat.byteNumber(0), "0")
        XCTAssertEqual(DiskFormat.byteUnit(0), "B")
        for count: Int64 in [1, 999, 1_000, 1_234_567, 1_000_000_000_000, .max, -1, .min] {
            XCTAssertEqual(DiskFormat.bytes(count), ByteCountFormatter.string(fromByteCount: count, countStyle: .decimal))
        }
    }

    func testAxisFormattingHandlesRoundedIntegerBoundariesAndHeadroom() throws {
        XCTAssertEqual(DiskFormat.axisBytes(Double(Int64.max)), DiskFormat.bytes(Int64.max))
        XCTAssertEqual(DiskFormat.axisBytes(Double(UInt64.max)), DiskFormat.bytes(UInt64.max))
        XCTAssertEqual(DiskFormat.axisBytes(1_234.9), DiskFormat.bytes(1_234))
        for value in [Double.nan, .infinity, -.infinity] {
            XCTAssertEqual(DiskFormat.axisBytes(value), "—")
        }
        let parser = NumberFormatter()
        parser.numberStyle = .decimal
        let headroom = DiskFormat.axisBytes(Double(UInt64.max) * 1.15)
        let suffix = " " + DiskFormat.byteUnit(UInt64.max)
        XCTAssertTrue(headroom.hasSuffix(suffix))
        let number = String(headroom.dropLast(suffix.count))
        XCTAssertEqual(try XCTUnwrap(parser.number(from: number)).doubleValue, 21.21, accuracy: 0.005)
    }

    func testHistoryChartDrawsUnsignedMaximumInBothAppearances() throws {
        guard #available(macOS 13.0, *) else { throw XCTSkip("Swift Charts requires macOS 13") }
        let snapshots = [
            Meta(id: "before", time: "2026-11-10T10:00:00Z", root: "/SampleDisk", scanned: UInt64(Int64.max)),
            Meta(id: "after", time: "2026-11-14T10:00:00Z", root: "/SampleDisk", scanned: .max),
        ]
        for scheme in [ColorScheme.light, .dark] {
            let chart = HistoryChartPlot(snapshots: snapshots, from: "before", to: "after", pick: { _ in })
            let (host, window) = AppLibraryFixture.mount(chart.environment(\.colorScheme, scheme))
            defer { window.contentView = nil }
            window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            XCTAssertGreaterThan(bitmap.pixelsWide, 0)
        }
    }

    func testADateInTheFutureIsNotShown() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertNotEqual(DiskFormat.fileDate(1_800_000_000 - 3_600, now: now), "—")
        XCTAssertNotEqual(DiskFormat.fileDate(1_800_000_000 + 3_600, now: now), "—")
        XCTAssertEqual(DiskFormat.fileDate(1_800_000_000 + 2 * 86_400, now: now), "—")
        XCTAssertEqual(DiskFormat.fileDate(Int64.max / 1_000_000_000, now: now), "—")
        XCTAssertEqual(DiskFormat.fileDate(0, now: now), "—")
    }
}
