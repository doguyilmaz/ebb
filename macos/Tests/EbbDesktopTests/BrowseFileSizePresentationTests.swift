import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class BrowseFileSizePresentationTests: XCTestCase {
    func testNameCellKeepsTheParentOfAFileStartingWithACombiningMark() throws {
        let coordinator = NativeFileTableCoordinator(state: ExploreState(), selection: .constant([]))
        let container = NativeFileTable.makeContainer(coordinator: coordinator)
        let table = try XCTUnwrap(container.scroll.documentView as? NativeFileTableView)
        let name = try XCTUnwrap(table.tableColumn(withIdentifier: .init("name")))
        let leaf = "\u{0301}image.png"
        let directory = "/Owned/Photos"
        coordinator.basePath = "/Owned"
        coordinator.update(items: [.init(path: directory + "/" + leaf, name: leaf, kind: "file", alloc: 1, bytes: 1, files: 1, modified: 0)], key: directory)
        let cell = try XCTUnwrap(coordinator.tableView(table, viewFor: name, row: 0) as? NativeFileCell)
        XCTAssertEqual(cell.name.stringValue, leaf)
        XCTAssertEqual(cell.detail.stringValue, "Photos")
    }

    func testTableAlignsPrimaryValuesAndRetainsOnlyMeaningfulLocationCaptions() throws {
        let filename = "Launch poster — " + String(repeating: "studio delivery notes — ", count: 8) + "Final.pdf"
        let items = [
            FileItem(path: "/Studio/" + filename, name: filename, kind: "file",
                     alloc: 335_544_320, bytes: 335_544_320, files: 111, modified: 1_700_000_000),
            FileItem(path: "/Studio/Archive/2026/" + filename, name: filename, kind: "file",
                     alloc: 134_217_728, bytes: 134_217_728, files: 21, modified: 1_600_000_000),
        ]
        for (theme, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            let state = ExploreState()
            let view = NativeFileTable(items: items, state: state, contextKey: "studio", basePath: "/Studio",
                filter: "", showsFileCount: true, selection: .constant([]), open: { _ in }, inspect: { _ in }, reveal: { _ in })
                .background(EbbTheme.panel).environment(\.colorScheme, scheme)
            let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: 1064, height: 330),
                appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NativeFileTableView }.first)
            let name = try XCTUnwrap(table.view(atColumn: 0, row: 0, makeIfNecessary: true) as? NativeFileCell)
            let size = try XCTUnwrap(table.view(atColumn: 1, row: 0, makeIfNecessary: true) as? NativeFileValueCell)
            let count = try XCTUnwrap(table.view(atColumn: 2, row: 0, makeIfNecessary: true) as? NativeFileValueCell)
            let modified = try XCTUnwrap(table.view(atColumn: 3, row: 0, makeIfNecessary: true) as? NativeFileValueCell)
            let sibling = try XCTUnwrap(table.view(atColumn: 0, row: 1, makeIfNecessary: true) as? NativeFileCell)
            for cell in [name, size, count, modified, sibling] { cell.layoutSubtreeIfNeeded() }
            XCTAssertTrue(name.detail.isHidden)
            XCTAssertEqual(name.name.lineBreakMode, .byTruncatingMiddle)
            XCTAssertEqual(sibling.detail.stringValue, "Archive/2026")
            XCTAssertEqual(name.toolTip, items[0].path)
            XCTAssertEqual(sibling.toolTip, items[1].path)
            func baseline(_ field: NSTextField) throws -> CGFloat {
                field.frame.maxY - round(try XCTUnwrap(field.font).ascender)
            }
            for value in [count.value, modified.value] {
                XCTAssertEqual(try baseline(value), try baseline(name.name), accuracy: 1)
            }
            XCTAssertEqual(name.name.frame.midY, name.check.frame.midY, accuracy: 2)
            let share = try XCTUnwrap(size.share)
            XCTAssertEqual((size.value.frame.maxY + share.frame.minY) / 2, name.check.frame.midY, accuracy: 4)
            let captioned = try [1, 2, 3].map { try XCTUnwrap(table.view(atColumn: $0, row: 1, makeIfNecessary: true) as? NativeFileValueCell) }
            for cell in captioned {
                cell.layoutSubtreeIfNeeded()
                XCTAssertEqual(try baseline(cell.value), try baseline(sibling.name), accuracy: 1)
            }
            XCTAssertGreaterThan(try baseline(sibling.name), try baseline(name.name))
            let labels = ["Size", "Files", size.value.stringValue, count.value.stringValue]
            let rec = try RenderedViewText.frames(in: host, labels: labels)
            let frames = try labels.map { try XCTUnwrap(rec[$0], $0) }
            let trailing = try RenderedHeadingPixels.trailingEdges(in: host, headings: frames, minimumContrast: 0.22)
            XCTAssertEqual(trailing[0], trailing[2], accuracy: 4)
            XCTAssertEqual(trailing[1], trailing[3], accuracy: 4)
            if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                let png = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                try png.write(to: URL(fileURLWithPath: directory).appendingPathComponent("browse-columns-\(theme).png"))
            }
        }
    }

    func testListedSizeSharesUseAlignedTextAndAnAccessibleMeaning() throws {
        let coordinator = NativeFileTableCoordinator(state: ExploreState(), selection: .constant([]))
        let container = NativeFileTable.makeContainer(coordinator: coordinator)
        let table = try XCTUnwrap(container.scroll.documentView as? NativeFileTableView)
        let size = try XCTUnwrap(table.tableColumn(withIdentifier: NSUserInterfaceItemIdentifier("size")))
        let files = [30, 10, 0].enumerated().map { index, bytes in
            FileItem(path: "/Owned/\(index).bin", name: "\(index).bin", kind: "file", alloc: UInt64(bytes),
                     bytes: UInt64(bytes), files: 1, modified: 0)
        }
        coordinator.update(items: files, key: "all")
        for (row, fraction) in [0.75, 0.25, 0.0].enumerated() {
            let cell = try XCTUnwrap(coordinator.tableView(table, viewFor: size, row: row) as? NativeFileValueCell)
            cell.frame = CGRect(x: 0, y: 0, width: size.width, height: table.rowHeight)
            cell.layoutSubtreeIfNeeded()
            let expected = fraction.formatted(.percent)
            let share = try XCTUnwrap(cell.share)
            XCTAssertEqual(share.stringValue, expected)
            XCTAssertEqual(share.accessibilityLabel(), expected + " of listed allocated space")
            XCTAssertGreaterThan(share.frame.width, 0)
            XCTAssertEqual(share.frame.maxX, cell.value.frame.maxX)
            XCTAssertFalse(share.frame.intersects(cell.value.frame))
            cell.setSizeShare(nil)
            XCTAssertTrue(share.isHidden)
            XCTAssertTrue(share.stringValue.isEmpty)
            XCTAssertNil(cell.toolTip)
        }

        coordinator.update(items: [files[2]], key: "zero")
        let zero = try XCTUnwrap(coordinator.tableView(table, viewFor: size, row: 0) as? NativeFileValueCell)
        zero.layoutSubtreeIfNeeded()
        XCTAssertNotEqual(zero.share?.isHidden, false)
        XCTAssertNil(zero.toolTip)
    }
}
