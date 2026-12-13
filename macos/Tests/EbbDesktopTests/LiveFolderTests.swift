import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class LiveFolderTests: XCTestCase {
    typealias Sample = LiveFolderResponse

    private var rows: [Sample.Row] {
        ["Movies", "Archive", "Photos", String(repeating: "Projects 東京 ", count: 12), "Downloads"]
            .enumerated().map { Sample.Row(id: UInt32($0.offset + 1), name: $0.element, bytes: UInt64(5 - $0.offset) * 1_000_000_000) }
    }

    private func root(_ rows: [Sample.Row], epoch: UInt64 = 1) -> Sample {
        Sample(epoch: epoch, folder: Sample.Folder(id: 0, bytes: 16_000_000_000, files: 703, matches: 314, folders: rows))
    }

    func testPreviewOnlyRunsDuringSupportedWalks() async {
        let store = EbbStore()
        store.liveScan.progress = .init(phase: "reading-files")
        XCTAssertFalse(store.canPreviewScan)
        store.engineCapabilities.insert("live-folders-v1")
        XCTAssertTrue(store.canPreviewScan)
        store.liveScan.command = .stopping
        XCTAssertFalse(store.canPreviewScan)
        store.liveScan.command = .idle
        for phase in ["checking-changes", "analyzing"] {
            store.liveScan.progress = .init(phase: phase)
            XCTAssertFalse(store.canPreviewScan)
        }
        store.liveScan.progress = nil
        XCTAssertFalse(store.canPreviewScan)
    }

    func testRejectsLateFoldersAndResetsNavigationAcrossScans() async throws {
        var trail = LiveFolderTrail()
        let request = trail.query
        trail.accept(root(rows), for: request)
        trail.open(rows[0])
        let child = trail.query
        XCTAssertTrue(child.contains("folder=1"))
        XCTAssertTrue(child.contains("epoch=1"))
        trail.accept(root(rows), for: request)
        XCTAssertNil(trail.folder)
        let response = try JSONDecoder().decode(Sample.self, from: Data(#"{"epoch":1,"folder":{"id":1,"files":4,"matches":0,"bytes":213,"folders":[]}}"#.utf8))
        trail.accept(response, for: child)
        XCTAssertEqual(trail.folder?.files, 4)
        trail.accept(Sample(epoch: 1, folder: nil), for: child)
        XCTAssertEqual(trail.folder?.files, 4)
        trail.back()
        trail.accept(response, for: child)
        XCTAssertNil(trail.folder)
        trail.accept(root(rows), for: request)
        trail.open(rows[0])
        trail.accept(Sample(epoch: 2, folder: nil), for: child)
        XCTAssertEqual(trail.query, request)
        XCTAssertNil(trail.folder)
        trail.accept(root(rows, epoch: 2), for: request)
        trail.accept(Sample(epoch: 0, folder: nil), for: request)
        XCTAssertNil(trail.folder)
    }

    func testSearchIsLocalToOneLevelAndRejectsDelayedResponses() async {
        var trail = LiveFolderTrail()
        let initial = trail.query
        trail.accept(root(rows), for: initial)
        trail.search("Mix + 東京")
        let query = trail.query
        XCTAssertTrue(query.contains("%2B"))
        trail.accept(root(rows), for: initial)
        XCTAssertTrue(trail.waitingForMatches)
        XCTAssertEqual(trail.folder?.bytes, 16_000_000_000)
        trail.open(rows[0])
        XCTAssertTrue(trail.path.isEmpty)
        trail.accept(root([rows[2]]), for: query)
        XCTAssertFalse(trail.waitingForMatches)
        trail.open(rows[2])
        XCTAssertTrue(trail.filter.isEmpty)
        XCTAssertFalse(trail.query.contains("q="))
        trail.search("Sketch")
        trail.back()
        XCTAssertEqual(trail.query, query)
        XCTAssertEqual(trail.filter, "Mix + 東京")
        trail.accept(root(rows, epoch: 2), for: query)
        XCTAssertTrue(trail.filter.isEmpty)
        XCTAssertNil(trail.folder)
    }

    func testEarlySamplingBacksOffAndPastedSearchFitsTransport() {
        var trail = LiveFolderTrail()
        XCTAssertEqual(trail.refreshDelay(attempt: 0), 60_000_000)
        XCTAssertEqual(trail.refreshDelay(attempt: 3), 800_000_000)
        trail.accept(root(rows), for: trail.query)
        XCTAssertEqual(trail.refreshDelay(attempt: 0), 800_000_000)
        trail.search(String(repeating: "👨‍👩‍👧", count: 300))
        XCTAssertLessThanOrEqual(trail.filter.utf8.count, 1024)
        XCTAssertFalse(trail.filter.isEmpty)
    }

    func testChangingSizesKeepTargetsInPlace() async {
        var trail = LiveFolderTrail()
        trail.accept(root(rows), for: trail.query)
        var updated = Array(rows.reversed())
        updated[0] = Sample.Row(id: 5, name: "Downloads", bytes: 6_000_000_000)
        updated[2] = Sample.Row(id: 6, name: "Music", bytes: 4_500_000_000)
        trail.accept(root(updated), for: trail.query)
        XCTAssertEqual(trail.folder?.folders.map(\.id), [1, 2, 6, 4, 5])
        XCTAssertEqual(trail.folder?.folders.last?.bytes, 6_000_000_000)
        trail.open(rows[2])
        XCTAssertTrue(trail.path.isEmpty)
    }

    func testPreviewFitsScanDetailsAndWelcome() async throws {
        var trail = LiveFolderTrail()
        trail.accept(root(rows), for: trail.query)
        for width in [320.0, 348.0] {
            let panel = LiveFolderPanel(root: "/SampleDisk", trail: .constant(trail))
            let size = CGSize(width: width, height: 352)
            let (host, window) = AppLibraryFixture.mount(panel.background(EbbTheme.panel), size: size,
                appearance: NSAppearance(named: width == 320 ? .aqua : .darkAqua))
            defer { window.contentView = nil }
            let frames = try RenderedViewText.frames(in: host, labels: ["Live folders", "Downloads", "Read-only"])
            for label in ["Live folders", "Downloads", "Read-only"] {
                XCTAssertTrue(host.bounds.contains(try XCTUnwrap(frames[label])))
            }
            if let dir = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: rep)
                try XCTUnwrap(rep.representation(using: .png, properties: [:]))
                    .write(to: URL(fileURLWithPath: dir).appendingPathComponent("live-\(Int(width)).png"))
            }
        }
    }
}
