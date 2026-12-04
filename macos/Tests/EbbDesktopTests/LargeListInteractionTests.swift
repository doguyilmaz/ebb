import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class LargeListInteractionTests: XCTestCase {
    func testEquivalentDirectoryRefreshReusesRowsAcrossUpdatesAndReturn() throws {
        let state = ExploreState()
        let original = (0..<2000).map { index in
            FileItem(path: "/scan/Archive/Recording \(index).mov", name: "Recording \(index).mov",
                     kind: "file", alloc: UInt64(index), bytes: UInt64(index), files: 1, modified: 1)
        }
        let incoming = try JSONDecoder().decode([FileItem].self, from: JSONEncoder().encode(original))
        XCTAssertFalse(original.sharesFileStorage(with: incoming))
        let coordinator = NativeFileTableCoordinator(state: state, selection: .constant([]))
        let container = NativeFileTable.makeContainer(coordinator: coordinator)
        defer { coordinator.close(); container.scroll.documentView = nil }
        coordinator.update(items: original, key: "/scan|list")
        coordinator.update(items: incoming, key: "/scan|list")
        let start = ProcessInfo.processInfo.systemUptime
        for _ in 0..<120 { coordinator.update(items: incoming, key: "/scan|list") }
        let elapsed = (ProcessInfo.processInfo.systemUptime - start) * 1000
        print("BROWSE_REFRESH_MS rows=2000 updates=120 total=\(elapsed)")
        let retained = try XCTUnwrap(state.cachedFileRows)
        XCTAssertTrue(retained.source.sharesFileStorage(with: incoming))
        let reopened = state.tableRows(for: incoming)
        XCTAssertEqual(reopened.first?.alloc, 1999)
        XCTAssertTrue(reopened.source.sharesFileStorage(with: incoming))
    }

    func testReturningToNameSortedFilesPreservesNaturalOrderAndUsesCurrentProtection() throws {
        let state = ExploreState()
        state.tableSortColumn = "name"
        state.tableSortAscending = true
        var files = (0..<5000).map { index in
            let n = (index * 1093) % 5000
            let name = "Recording \(n).mov"
            return FileItem(path: "/scan/" + name, name: name, kind: "file", alloc: UInt64(n), bytes: UInt64(n), files: 1, modified: 1)
        }
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 850, height: 440), styleMask: [.borderless], backing: .buffered, defer: false)
        let repetitions = ProcessInfo.processInfo.environment["EBB_BENCH_NATIVE_LISTS"] == "1" ? 8 : 2
        var samples: [Double] = []
        for pass in 0...repetitions {
            if pass == repetitions {
                let file = files[0]
                files[0] = FileItem(path: file.path, name: file.name, kind: file.kind, alloc: file.alloc, bytes: file.bytes, files: 1, modified: 1, cloudProtected: true)
            }
            let coordinator = NativeFileTableCoordinator(state: state, selection: .constant([]))
            let container = NativeFileTable.makeContainer(coordinator: coordinator)
            coordinator.basePath = "/scan"
            window.contentView = container
            let table = try XCTUnwrap(coordinator.table)
            let start = ProcessInfo.processInfo.systemUptime
            coordinator.update(items: files, key: "/scan|list")
            window.layoutIfNeeded()
            container.layoutSubtreeIfNeeded()
            samples.append((ProcessInfo.processInfo.systemUptime - start) * 1000)
            XCTAssertEqual(table.numberOfRows, files.count)
            let first = try XCTUnwrap(table.view(atColumn: 0, row: 0, makeIfNecessary: true) as? NativeFileCell)
            let tenth = try XCTUnwrap(table.view(atColumn: 0, row: 10, makeIfNecessary: true) as? NativeFileCell)
            XCTAssertEqual(first.name.stringValue, "Recording 0.mov")
            XCTAssertEqual(tenth.name.stringValue, "Recording 10.mov")
            XCTAssertEqual(first.protectedMark.isHidden, pass != repetitions)
            var available = 0
            table.enumerateAvailableRowViews { _, _ in available += 1 }
            XCTAssertGreaterThan(available, 0)
            XCTAssertLessThan(available, 45)
            coordinator.close()
            window.contentView = nil
        }
        print("BROWSE_LIST_MS fresh=\(samples.first!) return=\(Array(samples.dropFirst().dropLast())) changed=\(samples.last!)")
    }

    func testLargeMatchListReflectsOffscreenChoicesWhenRowsAreReused() throws {
        let groups = (0..<16384).map { n in
            DuplicateGroup(size: 80, copies: [.init(path: "/scan/\(n)/original", bytes: 80), .init(path: "/scan/\(n)/other", bytes: 80)], wasted: 80)
        }
        let choices = DuplicateChoices()
        let (host, window) = AppLibraryFixture.mount(DuplicateMatchList(groups: groups, choices: choices), size: .init(width: 300, height: 440))
        defer { window.contentView = nil }
        let table = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSTableView }.first)
        let native = try XCTUnwrap(table.delegate as? DuplicateMatchListCoordinator)
        let revision = choices.resultRevision
        let visible = groups[1], last = try XCTUnwrap(groups.last)
        choices.include(false, group: last, revision: revision)
        native.update(groups)
        let start = ProcessInfo.processInfo.systemUptime
        for iteration in 0..<24 {
            choices.include(iteration.isMultiple(of: 2) == false, group: visible, revision: revision)
            native.update(groups)
        }
        let elapsed = (ProcessInfo.processInfo.systemUptime - start) * 1000
        XCTAssertEqual(table.selectedRow, 1)
        XCTAssertEqual(table.numberOfRows, groups.count)
        table.scrollRowToVisible(groups.count - 1)
        table.layoutSubtreeIfNeeded()
        let cell = try XCTUnwrap(table.view(atColumn: 0, row: groups.count - 1, makeIfNecessary: true) as? DuplicateMatchCell)
        XCTAssertTrue(cell.summary.stringValue.contains("Skipped"))
        var available = 0
        table.enumerateAvailableRowViews { _, _ in available += 1 }
        XCTAssertLessThan(available, 30)
        print("DUPLICATE_LIST_MS groups=\(groups.count) realized=\(available) updates=24 total=\(elapsed)")
    }

    func testSelectingMatchesInTheNativeRailRetainsTheLargeMatchDecision() async throws {
        let store = try OverviewFixture.store()
        store.section = .duplicates
        let count = ProcessInfo.processInfo.environment["EBB_BENCH_NATIVE_LISTS"] == "1" ? 8_192 : 640
        let copies = (0..<count).map { DuplicateCopy(path: "/SampleDisk/Folder \($0)/Copy.bin", bytes: 10) }
        let large = DuplicateGroup(size: 10, copies: copies)
        let small = DuplicateGroup(size: 20, copies: [.init(path: "/SampleDisk/A.bin", bytes: 20), .init(path: "/SampleDisk/B.bin", bytes: 20)])
        let result = DuplicateResult(root: "/SampleDisk", time: "checked", groups: [large, small])
        store.duplicates = .init(result: result)
        let choices = store.duplicateChoices
        await choices.resultProjection.load(.init(result: result, filter: choices.resultFilter), keeping: [:])
        choices.includeCopy(false, path: copies[1].path, in: large, revision: choices.resultRevision)
        let suite = "ebb-duplicate-navigation-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(true, forKey: "duplicates.comparison")
        let (host, window) = AppLibraryFixture.mount(ExactDuplicatesView(store: store).defaultAppStorage(defaults))
        defer { window.contentView = nil }
        let rail = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSTableView }.first { $0.delegate is DuplicateMatchListCoordinator })
        XCTAssertEqual(rail.numberOfRows, 2)
        let initialFrame = rail.convert(rail.visibleRect, to: host)
        let captions = AppLibraryFixture.views(host).compactMap { $0 as? DuplicateCaptionView }
        XCTAssertEqual(captions.count, 2)
        var cpuMS: [Double] = []
        for row in [1, 0, 1, 0, 1, 0] {
            let start = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
            rail.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
            host.layoutSubtreeIfNeeded()
            cpuMS.append(Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - start) / 1_000_000)
            let outline = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateOutlineView }.first)
            XCTAssertEqual(choices.selectedGroupID, row == 0 ? large.id : small.id)
            XCTAssertEqual(outline.numberOfRows, row == 0 ? count : 2)
            XCTAssertEqual(choices.leftCopies[large.id], [copies[1].path])
            XCTAssertEqual(rail.convert(rail.visibleRect, to: host), initialFrame)
            let displayed = AppLibraryFixture.views(host).compactMap { $0 as? DuplicateCaptionView }
            XCTAssertEqual(displayed.map(ObjectIdentifier.init), captions.map(ObjectIdentifier.init))
            let match = row == 0 ? large : small
            XCTAssertEqual(Set(displayed.map(\.path)), Set(match.copies.prefix(2).map(\.path)))
        }
        print("DUPLICATE_RAIL_CPU_MS copies=\(count) selectAndLayout=\(cpuMS)")
    }
}
