import AppKit
import EbbCore
import EbbRuntime
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class DuplicateComparisonTests: XCTestCase {
    private func group(_ index: Int, count: Int = 3) -> DuplicateGroup {
        .init(size: 4_000_000, copies: (0..<count).map { .init(path: "/SampleDisk/Creative projects/Archive \(index)-\($0)/Travel photograph — İstanbul 東京.png", mtime: 1_700_000_000, bytes: 4_000_000) })
    }
    func testCopySelectionOnlyChangesComparisonAndKeepsCollapsedGroupPreferences() throws {
        let choices = DuplicateChoices(), group = group(1)
        choices.collapsedGroups = ["unrelated-group"]
        let coordinator = DuplicateOutlineCoordinator(choices: choices); coordinator.showsGroups = false
        let scroll = DuplicateFilesOutline.makeScrollView(coordinator: coordinator)
        coordinator.update([group])
        let table = try XCTUnwrap(coordinator.table)
        XCTAssertEqual(table.numberOfRows, 3)
        XCTAssertEqual(table.accessibilityLabel(), "Copies of the selected file")
        XCTAssertEqual(table.accessibilityHelp(), "Select a copy to compare it. Press Space to keep the selected copy instead.")
        table.selectRowIndexes([2], byExtendingSelection: false)
        XCTAssertEqual(choices.comparison(in: group)?.path, group.copies[2].path)
        XCTAssertTrue(choices.kept.isEmpty)
        XCTAssertEqual(choices.collapsedGroups, ["unrelated-group"])
        coordinator.keep(try XCTUnwrap(table.item(atRow: 2) as? DuplicateOutlineNode))
        XCTAssertEqual(choices.selectedGroupID, group.id, "Keeping a copy must pin the open match even if its space ranking changes")
        XCTAssertEqual(group.copyToKeep(preferred: choices.kept[group.id])?.path, group.copies[2].path)
        XCTAssertNotEqual(choices.comparison(in: group)?.path, group.copies[2].path)
        XCTAssertNotNil(scroll.documentView)
        coordinator.showsGroups = true; coordinator.update([group])
        XCTAssertEqual(table.accessibilityLabel(), "Duplicate groups and copies")
        XCTAssertTrue(table.accessibilityHelp()?.contains("Expand a group") == true)
    }
    func testComparisonUsesAValidFallbackAfterTheSelectedCopyDisappears() {
        let choices = DuplicateChoices(), original = group(1)
        choices.compared[original.id] = original.copies[2].path
        let refreshed = DuplicateGroup(size: original.size, copies: Array(original.copies.prefix(2)))
        XCTAssertEqual(choices.comparison(in: refreshed)?.path, refreshed.copies[1].path)
    }
    func testScopedRequestUsesExactlyTheChosenLocation() async throws {
        await DesktopTransport.shared.reset()
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [DesktopURLProtocol.self]
        let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47340/api/v1")!, token: "fixture", session: URLSession(configuration: config))
        let store = EbbStore(); store.connection = .ready(client)
        await store.findDuplicates(minSize: 1_000_000, path: "/SampleDisk/Photos + Family")
        let sent = await DesktopTransport.shared.lastDuplicateRequest()
        XCTAssertEqual(sent, DuplicatesRequest(path: "/SampleDisk/Photos + Family", minSize: 1_000_000))
        await store.stop()
    }
    func testScopePresentationRejectsSiblingPrefixAndDoesNotFollowAcrossScanRoots() {
        XCTAssertTrue(DuplicateSearchScope.contains("/private/tmp/scan/Photos", in: "/tmp/scan"))
        XCTAssertFalse(DuplicateSearchScope.contains("/tmp/scanner/Photos", in: "/tmp/scan"))
        XCTAssertFalse(DuplicateSearchScope.contains("/tmp/scan/../elsewhere", in: "/tmp/scan"))
        let choices = DuplicateChoices(); choices.scopeRoot = "/scan"; choices.scopePath = "/scan/Photos"
        XCTAssertNil(choices.scope(for: "/different")); XCTAssertEqual(choices.scope(for: "/scan"), "/scan/Photos")
    }
    func testFolderPickerAliasesUseTheRecordedScanRootWithoutWideningScope() async throws {
        let selected = "/private/tmp/scan/Photos + Family/İstanbul 東京"
        let path = try XCTUnwrap(DuplicateSearchScope.pathInScan(selected, root: "/tmp/scan"))
        XCTAssertEqual(path, "/tmp/scan/Photos + Family/İstanbul 東京")
        XCTAssertEqual(DuplicateSearchScope.pathInScan("/var/folders/scan/PDFs", root: "/private/var/folders/scan"), "/private/var/folders/scan/PDFs")
        XCTAssertEqual(DuplicateSearchScope.pathInScan("/private/tmp/scan", root: "/tmp/scan"), "/tmp/scan")
        XCTAssertEqual(DuplicateSearchScope.pathInScan("/private/tmp/scan/Photos", root: "/tmp/scan/"), "/tmp/scan/Photos")
        XCTAssertEqual(DuplicateSearchScope.pathInScan("/Users/fixture", root: "/"), "/Users/fixture")
        for outside in ["/private/tmp/scanner/Photos", "/private/tmp/scan/../elsewhere", "/tmp/scan-link/Photos", "scan/Photos", "/tmp/scan/Photos\0"] {
            XCTAssertNil(DuplicateSearchScope.pathInScan(outside, root: "/tmp/scan"), outside)
        }
        await DesktopTransport.shared.reset()
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [DesktopURLProtocol.self]
        let client = try EbbClient(baseURL: URL(string: "http://127.0.0.1:47340/api/v1")!, token: "fixture", session: URLSession(configuration: config))
        let store = EbbStore(); store.connection = .ready(client)
        await store.findDuplicates(minSize: 1_000_000, path: path)
        let sent = await DesktopTransport.shared.lastDuplicateRequest()
        XCTAssertEqual(sent?.path, "/tmp/scan/Photos + Family/İstanbul 東京")
        await store.stop()
    }
    func testLeavingAComparisonReleasesItsOwnerWhilePreviewWorkIsPending() async {
        let gate = DuplicatePreviewGate()
        var state: DuplicatePreviewState? = DuplicatePreviewState(load: { _ in try await gate.load() })
        weak let released = state
        state?.start(.init(path: "/fixture.png", logicalBytes: 1, modified: 1, resultTime: "fixture"))
        await gate.waitUntilStarted()
        state = nil
        XCTAssertNil(released, "A pending preview must not retain a closed pane")
        await gate.release()
    }
    func testSearchProgressKeepsTheSameNativePanesAndFrames() throws {
        let store = try OverviewFixture.store(); store.section = .duplicates
        let result = DuplicateResult(root: "/SampleDisk", time: "2026-11-16T10:00:00Z", groups: [group(1)], minSize: 10_000_000, verification: "stable-files-v1")
        store.duplicates = DuplicatesState(result: result)
        let (host, window) = AppLibraryFixture.mount(DuplicatesView(store: store).buttonStyle(EbbButtonStyle()))
        defer { window.contentView = nil }
        let scrolls = AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }
        let frames = scrolls.map { $0.convert($0.bounds, to: host) }
        for (message, running, label) in [("Starting duplicate search…", false, "Starting search"), ("", true, "Comparing files"), ("Stopping duplicate search…", true, "Stopping"), ("", false, "Search stopped")] {
            store.busyAction = message.isEmpty ? nil : message
            store.duplicates = DuplicatesState(running: running, stopped: label == "Search stopped", result: result)
            host.layoutSubtreeIfNeeded()
            let labels = [label, "Last search"]
            let text = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels { XCTAssertNotNil(text[label], label) }
            let current = AppLibraryFixture.views(host)
            for (index, scroll) in scrolls.enumerated() {
                XCTAssertTrue(current.contains { $0 === scroll }); XCTAssertEqual(scroll.convert(scroll.bounds, to: host), frames[index])
            }
        }
    }
    func testEngineStampIsDecodedWithoutChangingRemovalAuthority() throws {
        let data = Data(#"{"path":"/scan/photo.png","mtime":1700000000,"bytes":4096,"stamp":{"dev":42,"ino":9,"size":3000,"modified":1700000000000000123,"changed":1700000000000000456,"mode":420,"links":1}}"#.utf8)
        let copy = try JSONDecoder().decode(DuplicateCopy.self, from: data)
        XCTAssertEqual(copy.stamp?.modified, 1_700_000_000_000_000_123)
        let selection = DuplicateResult(root: "/scan", time: "shown", groups: [.init(size: 3000, copies: [copy, .init(path: "/scan/other.png")])]).removalSelection()
        let wire = try JSONSerialization.jsonObject(with: JSONEncoder().encode(selection)) as? [String: Any]
        XCTAssertEqual(Set(wire?.keys.map { $0 } ?? []), ["resultTime", "keepPaths"])
    }
    func testNativeComparisonLayoutsKeepBothCopiesReadableWithoutOuterScrolling() throws {
        for (name, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            var compactCopiesHeading: CGFloat?
            for size in [CGSize(width: 1112, height: 704), CGSize(width: 1292, height: 864)] {
                let store = try OverviewFixture.store(); store.section = .duplicates
                store.duplicates = DuplicatesState(result: .init(root: "/SampleDisk", time: "2026-11-16T10:00:00Z", groups: (0..<30).map { group($0) }, minSize: 10_000_000, verification: "stable-files-v1"))
                let (host, window) = AppLibraryFixture.mount(DuplicatesView(store: store).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper), size: size)
                defer { window.contentView = nil }; window.appearance = NSAppearance(named: name == "dark" ? .darkAqua : .aqua); host.layoutSubtreeIfNeeded()
                var words = try RenderedViewText.frames(in: host, labels: ["Duplicates", "Matching files", "Kept copy", "Compare with", "All copies"])
                // The disabled native button is visible but whole-window OCR can
                // drop its last glyph. Recognize the unchanged label in its footer.
                let footer = CGRect(x: 0, y: host.bounds.height - 80, width: host.bounds.width, height: 80)
                words.merge(try RenderedViewText.frames(in: host, labels: ["Review extra copies"], region: footer)) { _, new in new }
                for label in ["Duplicates", "Matching files", "Kept copy", "Compare with", "All copies", "Review extra copies"] { XCTAssertNotNil(words[label], label) }
                let outline = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? DuplicateOutlineView }.first)
                XCTAssertGreaterThanOrEqual(outline.enclosingScrollView?.contentSize.height ?? 0, 120, "At least two copies must fit at the supported minimum size")
                let lastRequiredRow = size.height > 704 ? 2 : 1
                let row = outline.rect(ofRow: lastRequiredRow)
                XCTAssertGreaterThan(row.height, 0)
                XCTAssertGreaterThanOrEqual(outline.visibleRect.maxY, row.maxY, "The actual last required copy row must fit without scrolling")
                let copiesHeading = try XCTUnwrap(words["All copies"]).minY
                if let compactCopiesHeading {
                    XCTAssertGreaterThanOrEqual(copiesHeading - compactCopiesHeading, 90, "A taller window must give the paired previews more room")
                } else { compactCopiesHeading = copiesHeading }
                let keptHeading = try XCTUnwrap(words["Kept copy"])
                let comparedHeading = try XCTUnwrap(words["Compare with"])
                // OCR can include part of the leading symbol in its glyph bounds.
                // Use the two label midpoints to detect a displaced heading row.
                XCTAssertEqual(keptHeading.midY, comparedHeading.midY, accuracy: 3)
                let matches = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSTableView }.first { !($0 is NSOutlineView) })
                XCTAssertLessThanOrEqual(matches.tableColumns[0].width, (matches.enclosingScrollView?.contentSize.width ?? 0) + 1, "The filename column must fit, not clip its trailing text")
                if let directory = ProcessInfo.processInfo.environment["EBB_DUPLICATE_RENDER_DIR"] {
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("duplicates-\(Int(size.width))-\(name).png"))
                }
            }
        }
    }
}
