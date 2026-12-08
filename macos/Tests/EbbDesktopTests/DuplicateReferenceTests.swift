import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class DuplicateReferenceTests: XCTestCase {
    override class func setUp() {
        super.setUp()
        UserDefaults.standard.register(defaults: ["duplicates.comparison": true])
    }

    func testReferenceRequestRequiresCapabilityAndDoesNotSendSizeThreshold() async throws {
        await DesktopTransport.shared.reset()
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [DesktopURLProtocol.self]
        let client = try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47340/api/v1")), token: "fixture", session: URLSession(configuration: config))
        let store = EbbStore(); store.connection = .ready(client)
        await store.findDuplicates(minSize: 100_000_000, path: "/scan/Photos", referencePath: "/scan/Photos/İstanbul 東京.png")
        let refused = await DesktopTransport.shared.lastDuplicateRequest()
        XCTAssertNil(refused); XCTAssertTrue(store.error?.contains("updated ebb engine") == true)
        store.engineCapabilities.insert("duplicate-reference-search-v1")
        await store.findDuplicates(minSize: 100_000_000, path: "/scan/Photos", referencePath: "/scan/Photos/İstanbul 東京.png")
        let sent = await DesktopTransport.shared.lastDuplicateRequest()
        XCTAssertEqual(sent, DuplicatesRequest(path: "/scan/Photos", referencePath: "/scan/Photos/İstanbul 東京.png"))
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(sent)) as? [String: Any])
        XCTAssertNil(body["minSize"])
        await store.stop()
    }

    func testSavedReferenceAndIncompleteResultDecodeWithoutBreakingLegacyResults() throws {
        let old = Data(#"{"root":"/scan","time":"saved","groups":[],"wasted":0,"hashed":0,"elapsed":0}"#.utf8)
        let legacy = try JSONDecoder().decode(DuplicateResult.self, from: old)
        XCTAssertNil(legacy.referencePath); XCTAssertEqual(legacy.skipped, 0)
        let reference = DuplicateResult(root: "/scan", time: "saved", referencePath: "/scan/chosen.pdf", skipped: 3)
        XCTAssertEqual(try JSONDecoder().decode(DuplicateResult.self, from: JSONEncoder().encode(reference)), reference)
        let choices = DuplicateChoices(); choices.referenceRoot = "/scan"; choices.referencePath = reference.referencePath
        XCTAssertNil(choices.reference(for: "/other")); XCTAssertEqual(choices.reference(for: "/scan"), reference.referencePath)
        choices.clearReference(); XCTAssertNil(choices.reference(for: "/scan")); XCTAssertNil(choices.referenceRoot)
    }

    func testIncompleteFailedAndStoppedSearchesNeverClaimThereAreNoCopies() {
        let partial = DuplicateResult(root: "/scan", time: "saved", referencePath: "/scan/chosen.pdf", skipped: 1)
        XCTAssertEqual(DuplicateSearchOutcome(result: partial, running: false).title, "Some files could not be checked")
        XCTAssertTrue(DuplicateSearchOutcome(result: partial, running: false).message.contains("1 file was"))
        XCTAssertEqual(DuplicateSearchOutcome(result: partial, running: false, error: "changed").title, "Search could not finish")
        XCTAssertEqual(DuplicateSearchOutcome(result: partial, running: false, stopped: true).title, "Search stopped")
        XCTAssertEqual(DuplicateSearchOutcome(result: partial, running: true).title, "Searching for duplicates…")
        let checked = DuplicateResult(root: "/scan", time: "saved", referencePath: "/scan/chosen.pdf")
        XCTAssertEqual(DuplicateSearchOutcome(result: checked, running: false).title, "No identical copies found")
    }

    func testSwitchingBetweenBroadAndReferenceResultsKeepsRightHandActionsVisible() async throws {
        let store = try OverviewFixture.store()
        store.engineCapabilities = ["duplicate-reference-search-v1", "verified-duplicate-removal-v1"]
        let group = DuplicateGroup(size: 4_000_000, copies: [.init(path: "/tmp/ebb-desktop-qa-fixture/SampleDisk/Duplicate preview QA — long workspace/Originals/original.png"), .init(path: "/tmp/ebb-desktop-qa-fixture/SampleDisk/Duplicate preview QA — long workspace/Copies/copy.png")])
        store.duplicates = DuplicatesState(result: .init(root: "/SampleDisk", time: "initial", groups: [group], verification: "stable-files-v1"))
        store.section = .duplicates
        let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store), size: .init(width: 1200, height: 740))
        defer { window.contentView = nil }
        for index in 0..<4 {
            let focused = index.isMultiple(of: 2)
            store.duplicates = DuplicatesState(result: .init(root: "/SampleDisk", time: "transition-\(index)", groups: [group], verification: "stable-files-v1", referencePath: focused ? group.copies[0].path : nil))
            await Task.yield()
            host.layoutSubtreeIfNeeded()
            let outline = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSOutlineView }.first)
            XCTAssertEqual(outline.numberOfRows, 2)
            let frame = try XCTUnwrap(outline.enclosingScrollView).convert(outline.enclosingScrollView!.bounds, to: host)
            XCTAssertTrue(host.bounds.contains(frame))
            XCTAssertLessThanOrEqual(outline.rect(ofColumn: outline.numberOfColumns - 1).maxX, outline.visibleRect.maxX + 1, "Finder and keep columns must stay inside the native viewport")
            let words = try RenderedViewText.frames(in: host, labels: ["Remove 1 extra copy", "Keep this"])
            for label in ["Remove 1 extra copy", "Keep this"] {
                let bounds = try XCTUnwrap(words[label], "Right-hand action must be painted after switching result mode")
                XCTAssertGreaterThan(bounds.width, 20); XCTAssertLessThanOrEqual(bounds.maxX, host.bounds.width)
            }
            XCTAssertEqual(AppLibraryFixture.views(host).compactMap { $0 as? NSTableView }.count, focused ? 1 : 2)
        }
    }

    func testChangingKeeperShowsWhetherTheReferenceIsInReview() throws {
        let reference = "/SampleDisk/Original/Studio.pdf"
        let backup = "/SampleDisk/Backup/Studio.pdf"
        let group = DuplicateGroup(size: 100, copies: [.init(path: reference), .init(path: backup)])
        let result = DuplicateResult(root: "/SampleDisk", time: "saved", groups: [group], referencePath: reference)
        let choices = DuplicateChoices()
        let (host, window) = AppLibraryFixture.mount(
            DuplicateComparisonWorkspace(result: result, matches: [group], choices: choices, reveal: nil,
                                         supportsCopyReview: true), size: .init(width: 1112, height: 620))
        defer { window.contentView = nil }
        let stays = "This file stays in place", proposed = "Selected for Trash review"
        func check(_ message: String) throws {
            host.layoutSubtreeIfNeeded()
            let labels = try RenderedViewText.frames(in: host, labels: [stays, proposed])
            XCTAssertNotNil(labels[message])
            XCTAssertNil(labels[message == stays ? proposed : stays])
        }
        try check(stays)
        choices.keep(backup, in: group)
        try check(proposed)
        if let directory = ProcessInfo.processInfo.environment["EBB_DUPLICATE_RENDER_DIR"] {
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                .write(to: URL(fileURLWithPath: directory).appendingPathComponent("reference-selected.png"))
        }
        XCTAssertEqual(result.removalSelection(keeping: choices.kept).keepPaths, [backup])
        choices.includeCopy(false, path: reference, in: group, revision: choices.resultRevision)
        try check(stays)
        XCTAssertFalse(result.removalSelection(keeping: choices.kept, leaving: choices.leftCopies).hasTargets)
        choices.includeCopy(true, path: reference, in: group, revision: choices.resultRevision)
        choices.include(false, group: group, revision: choices.resultRevision)
        try check(stays)
    }

    func testReferenceKeepsItsPanesWhileWorkingAndEnlargesToFullWidth() throws {
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            for width: CGFloat in [1112, 1292] {
                let store = try OverviewFixture.store(); store.section = .duplicates
                store.engineCapabilities.insert("duplicate-reference-search-v1")
                let reference = "/SampleDisk/Creative projects/Travel photograph — İstanbul 東京 — final original.png"
                let group = DuplicateGroup(size: 4_000_000, copies: [.init(path: reference), .init(path: "/SampleDisk/Backups/Travel photograph.png")])
                let result = DuplicateResult(root: "/SampleDisk", time: "2026-11-16T10:00:00Z", groups: [group], minSize: 10_000_000, verification: "stable-files-v1")
                store.duplicateChoices.referenceRoot = "/SampleDisk"; store.duplicateChoices.referencePath = reference
                // Previous broad-result filters must not hide the sole reference match.
                store.duplicateChoices.category = .pdfs; store.duplicateChoices.filter = "does-not-match"
                store.duplicates = DuplicatesState(result: .init(root: result.root, time: result.time, groups: [group], verification: "stable-files-v1", referencePath: reference, skipped: 2))
                let (host, window) = AppLibraryFixture.mount(DuplicatesView(store: store).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper), size: .init(width: width, height: 704))
                defer { window.contentView = nil }
                window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua)
                host.layoutSubtreeIfNeeded()
                let scrolls = AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }
                let frames = scrolls.map { $0.convert($0.bounds, to: host) }
                let required = ["Search in", "Search again", "Reference file", "Kept copy", "Compare with", "To remove", "2 unchecked"]
                let labels = try RenderedViewText.frames(in: host, labels: required)
                for label in required { XCTAssertNotNil(labels[label], label) }
                for (index, scroll) in scrolls.enumerated() {
                    XCTAssertTrue(AppLibraryFixture.views(host).contains { $0 === scroll })
                    XCTAssertEqual(scroll.convert(scroll.bounds, to: host), frames[index])
                }
                let tables = AppLibraryFixture.views(host).compactMap { $0 as? NSTableView }
                XCTAssertEqual(tables.count, 1, "The reference rail shows the source and leaves matching copies in the comparison pane")
                XCTAssertEqual(tables.first?.numberOfRows, 2, "Broad-search filters must not hide the selected file's copies")
                let headings = try RenderedHeadingPixels.topEdges(in: host, headings: ["Kept copy", "Compare with"].map { try XCTUnwrap(labels[$0]) })
                XCTAssertEqual(headings[0], headings[1], accuracy: 1)
                if let directory = ProcessInfo.processInfo.environment["EBB_DUPLICATE_RENDER_DIR"] {
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("reference-\(Int(width))-\(appearance).png"))
                }
                for (busy, running) in [("Starting duplicate search…", false), ("", true), ("Stopping duplicate search…", true)] {
                    store.busyAction = busy.isEmpty ? nil : busy
                    store.duplicates = DuplicatesState(running: running, result: store.duplicates?.result)
                    host.layoutSubtreeIfNeeded()
                    for (index, scroll) in scrolls.enumerated() { XCTAssertEqual(scroll.convert(scroll.bounds, to: host), frames[index]) }
                }
                store.duplicateChoices.comparisonExpanded = true
                host.layoutSubtreeIfNeeded()
                let expanded = try RenderedViewText.frames(in: host, labels: ["Reference file", "Kept copy", "Compare with"])
                XCTAssertNil(expanded["Reference file"])
                XCTAssertGreaterThan(try XCTUnwrap(expanded["Compare with"]).minX - XCTUnwrap(expanded["Kept copy"]).minX, width * 0.4)
                let expandedCopies = AppLibraryFixture.views(host).compactMap { $0 as? NSTableView }
                XCTAssertEqual(expandedCopies.count, 1)
                XCTAssertTrue(expandedCopies.first === tables.first)
                XCTAssertEqual(expandedCopies.first?.numberOfRows, 2)
            }
        }
    }
}
