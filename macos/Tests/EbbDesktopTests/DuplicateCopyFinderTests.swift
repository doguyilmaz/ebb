import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class DuplicateCopyFinderTests: XCTestCase {
    func testFinderStaysDismissedAfterItsMatchDisappears() async throws {
        let groups = [6, 2].map { count in
            DuplicateGroup(size: UInt64(count), copies: (0..<count).map { offset in
                DuplicateCopy(path: "/Owned/Folder \(offset)/File-\(count)", bytes: UInt64(count))
            })
        }
        let result = DuplicateResult(root: "/Owned", time: "fixture", groups: groups, verification: "stable-files-v1")
        let choices = DuplicateChoices()
        choices.focus(groups[0])
        choices.includeCopy(false, path: groups[0].copies[2].path, in: groups[0], revision: choices.resultRevision)
        let draft = choices.reviewDraft
        let (host, window) = AppLibraryFixture.mount(
            DuplicateComparisonWorkspace(result: result, matches: groups, choices: choices, reveal: nil, finderGroupID: groups[0].id))
        defer { window.contentView = nil }
        func settle() async throws {
            for _ in 0..<3 {
                try await Task.sleep(nanoseconds: 10_000_000)
                window.layoutIfNeeded()
            }
        }
        func finderIsOpen() -> Bool {
            AppLibraryFixture.views(host).contains { $0 is PaletteSearchField }
        }
        try await settle()
        let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? PaletteTableView }.first)
        let oldPicker = try XCTUnwrap((table.delegate as? DuplicateCopySearchList.Coordinator)?.input)
        XCTAssertEqual(table.numberOfRows, 5)
        choices.focus(groups[1])
        try await settle()
        XCTAssertFalse(finderIsOpen())
        choices.focus(groups[0])
        try await settle()
        XCTAssertFalse(finderIsOpen(), "Returning to the earlier match must leave the workspace interactive")
        oldPicker.choose(oldPicker.rows, 3)
        XCTAssertNil(choices.takeComparisonReveal(for: groups[0].id))
        XCTAssertEqual(choices.reviewDraft, draft)
    }

    func testSearchOmitsTheKeeperAndJumpLeavesReviewChoicesAlone() async throws {
        let copies = (0..<24000).map { index in
            DuplicateCopy(path: "/Owned/Archive \(index)/photo.jpg", bytes: 4096)
        }
        let group = DuplicateGroup(size: 4096, copies: copies)
        let choices = DuplicateChoices()
        let revision = choices.resultRevision
        choices.keep(copies[1234].path, in: group)
        choices.includeCopy(false, path: copies[23456].path, in: group, revision: revision)
        let draft = choices.reviewDraft
        let rows = DuplicateCopySearchRows(group: group, keeper: 1234)
        XCTAssertEqual(rows.count, 23999)
        XCTAssertEqual(rows.copy(at: 1233)?.path, copies[1233].path)
        XCTAssertEqual(rows.copy(at: 1234)?.path, copies[1235].path)
        XCTAssertNil(rows.copy(at: rows.count))
        let worker = DuplicateCopySearch()
        let start = ProcessInfo.processInfo.systemUptime
        let filtered = try await worker.rows(in: rows, matching: "ARCHIVE 23456/")
        print("COPY_FINDER_SEARCH copies=24000 matches=\(filtered.count) ms=\((ProcessInfo.processInfo.systemUptime - start) * 1000)")
        XCTAssertEqual(filtered.count, 1)
        let destination = try XCTUnwrap(filtered.copy(at: 0)?.path)
        choices.chooseComparison(destination, in: group, revision: revision)
        XCTAssertEqual(choices.comparisonPair(in: group)?.compared.path, destination)
        XCTAssertEqual(choices.takeComparisonReveal(for: group.id), destination)
        XCTAssertEqual(choices.reviewDraft, draft)
        let keeperOnly = try await worker.rows(in: rows, matching: copies[1234].path)
        XCTAssertEqual(keeperOnly.count, 0)
        choices.chooseComparison(copies[1234].path, in: group, revision: revision)
        choices.chooseComparison("/Owned/missing", in: group, revision: revision)
        XCTAssertNil(choices.takeComparisonReveal(for: group.id))
        choices.resetResultChoices()
        choices.chooseComparison(destination, in: group, revision: revision)
        XCTAssertNil(choices.takeComparisonReveal(for: group.id))
    }

    func testClosingFinderReleasesTheTableAndItsResultRows() async throws {
        weak var table: PaletteTableView?
        weak var rows: DuplicateCopySearchRows?
        let group = DuplicateGroup(size: 4096, copies: [
            .init(path: "/Owned/A/photo.jpg", bytes: 4096),
            .init(path: "/Owned/B/photo.jpg", bytes: 4096)
        ])
        let (host, window) = AppLibraryFixture.mount(
            DuplicateCopyFinder(group: group, keeper: 0, position: 1, choose: { _ in }, close: {}),
            size: CGSize(width: 384, height: 308))
        defer { window.contentView = nil }
        table = AppLibraryFixture.views(host).compactMap { $0 as? PaletteTableView }.first
        rows = (table?.dataSource as? DuplicateCopySearchList.Coordinator)?.input.rows
        XCTAssertNotNil(rows)
        host.rootView = AnyView(EmptyView())
        host.layoutSubtreeIfNeeded()
        for _ in 0..<80 where table != nil || rows != nil {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertNil(table)
        XCTAssertNil(rows)
    }

    func testNativeSearchAndReturnChooseTheDisplayedFileAndEscapeLeavesItAlone() async throws {
        let group = DuplicateGroup(size: 4096, copies: (0..<1200).map {
            DuplicateCopy(path: "/Owned/Folder \($0)/photo.jpg", bytes: 4096)
        })
        var chosen: [String] = []
        var dismissed = 0
        let finder = DuplicateCopyFinder(group: group, keeper: 1, position: 1199, root: "/Owned", choose: { chosen.append($0) },
                                         close: { dismissed += 1 })
        let (host, window) = AppLibraryFixture.mount(finder, size: CGSize(width: 384, height: 308))
        defer { window.contentView = nil }
        let field = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? PaletteSearchField }.first)
        let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? PaletteTableView }.first)
        let input = try XCTUnwrap(field.delegate as? PaletteSearchInputCoordinator)
        let editor = NSTextView()
        func command(_ selector: Selector) {
            XCTAssertTrue(input.control(field, textView: editor, doCommandBy: selector))
        }
        func enter(_ text: String) {
            field.stringValue = text
            input.controlTextDidChange(.init(name: NSControl.textDidChangeNotification, object: field))
        }
        func waitForRows(_ count: Int) async throws {
            let start = ProcessInfo.processInfo.systemUptime
            while table.numberOfRows != count || !table.isEnabled {
                guard ProcessInfo.processInfo.systemUptime - start < 4 else { XCTFail("Results did not settle"); return }
                try await Task.sleep(nanoseconds: 10_000_000)
                window.layoutIfNeeded()
            }
        }
        XCTAssertEqual(table.numberOfRows, 1199)
        XCTAssertLessThan(table.rows(in: table.visibleRect).length, 9)
        XCTAssertEqual(table.selectedRow, 1198)
        enter("Folder 11")
        command(#selector(NSResponder.insertNewline(_:)))
        XCTAssertTrue(chosen.isEmpty)
        try await waitForRows(111)
        command(#selector(NSResponder.moveDown(_:)))
        command(#selector(NSResponder.insertNewline(_:)))
        XCTAssertEqual(chosen, ["/Owned/Folder 110/photo.jpg"])
        let cell = try XCTUnwrap(table.view(atColumn: 0, row: 1, makeIfNecessary: true) as? PaletteResultCell)
        XCTAssertEqual(cell.name.stringValue, "Folder 110")
        XCTAssertEqual(cell.detail.stringValue, "photo.jpg")
        if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
            for appearance in ["light", "dark"] {
                let theme = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua)
                host.appearance = theme
                window.appearance = theme
                host.layoutSubtreeIfNeeded()
                let url = URL(fileURLWithPath: directory).appendingPathComponent("find-copy-" + appearance + ".png")
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                let image = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: image)
                try XCTUnwrap(image.representation(using: .png, properties: [:])).write(to: url)
            }
        }
        enter("Folder 1/")
        try await waitForRows(0)
        command(#selector(NSResponder.insertNewline(_:)))
        XCTAssertEqual(chosen.count, 1)
        enter("")
        try await waitForRows(1199)
        XCTAssertEqual(table.selectedRow, 1198)
        command(#selector(NSResponder.cancelOperation(_:)))
        XCTAssertEqual(dismissed, 1)
        XCTAssertEqual(chosen.count, 1)
    }
}
