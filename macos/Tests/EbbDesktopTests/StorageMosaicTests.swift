import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class StorageMosaicTests: XCTestCase {
    func testCapacityUsesTheWholeFieldWithoutInventingSpace() {
        for (used, free, expected) in [(0, 100, 0), (77, 23, 539), (100, 0, 700)] {
            let field = StorageMosaic(capacity: 100, used: UInt64(used), free: UInt64(free))
            XCTAssertEqual(field.ranges(count: 700), [0..<expected, expected..<700])
        }
        XCTAssertTrue(StorageMosaic(capacity: 0, used: 0, free: 0).ranges(count: 100).isEmpty)
        XCTAssertTrue(StorageMosaic(capacity: 500, used: 480, free: 21).bands.isEmpty)
        XCTAssertTrue(StorageMosaic(capacity: 1, used: 0, free: .max).bands.isEmpty)
        let full = StorageMosaic(capacity: .max, used: .max, free: 0)
        XCTAssertEqual(full.ranges(count: 100).first, 0..<100)
    }

    func testBandsPreservePaletteAndCountRemainderExactlyOnce() throws {
        let slice = try DenseDiskMapFixture.slice()
        let store = try OverviewFixture.store(slice: slice)
        let scan = try XCTUnwrap(store.status?.last)
        let field = try XCTUnwrap(StorageMosaic(snapshot: scan, slice: slice))
        XCTAssertEqual(field.bands.count, 6)
        XCTAssertEqual(field.bands.first?.kind, .item(11))
        XCTAssertEqual(field.bands.last?.kind, .remainder)
        XCTAssertEqual(field.bands.reduce(UInt64(0)) { $0 + $1.bytes }, scan.scanned)
        for count in [1, 7, 669, 2016] {
            XCTAssertEqual(field.ranges(count: count).flatMap(Array.init), Array(0..<count))
        }
        XCTAssertNil(StorageMosaic(snapshot: scan, slice: try OverviewFixture.map(at: "/Elsewhere")))
        XCTAssertNil(StorageMosaic(snapshot: scan, slice: try OverviewFixture.map()))
    }

    func testHoverMatchesEachCellAtPartialColumnBoundaries() {
        for band in [0..<1, 1..<4, 4..<16, 16..<20, 20..<20] {
            let rects = StorageMosaic.hitRects(band, rows: 5, columns: 4, size: CGSize(width: 40, height: 50))
            XCTAssertLessThanOrEqual(rects.count, 3)
            for i in 0..<20 {
                let point = CGPoint(x: (i / 5) * 10 + 5, y: (i % 5) * 10 + 5)
                XCTAssertEqual(rects.contains { $0.contains(point) }, band.contains(i))
            }
        }
    }

    func testDetailsShowFolderBreakdownSeparatelyFromCapacity() throws {
        let slice = try DenseDiskMapFixture.slice(folders: [
            "Audio", "Mail", "Notes", "Research", "Photos", "Projects", "Applications", "Movies"
        ])
        let store = try OverviewFixture.store(slice: slice)
        for dark in [false, true] {
            let view = ExpandedChartPane(store: store, chart: .capacity).buttonStyle(EbbButtonStyle())
                .environment(\.colorScheme, dark ? .dark : .light)
            let (host, window) = AppLibraryFixture.mount(view, appearance: NSAppearance(named: dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let labels = ["Inside the last scan", "Movies", "Other items", "Included in the scan", "Protected folders included"]
            let words = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels {
                let frame = try XCTUnwrap(words[label], label)
                XCTAssertTrue(host.bounds.contains(frame), label)
            }
            try renderFixture(host, name: dark ? "mosaic-detail-dark" : "mosaic-detail-light")
        }
    }
}
