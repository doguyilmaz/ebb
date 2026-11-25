import AppKit
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class OverviewWindowLayoutTests: XCTestCase {
    func testDefaultStoragePaneHasNoOuterScrollerAtTheSmallestSupportedContentSize() throws {
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            for size in [CGSize(width: 1112, height: 704), CGSize(width: 1292, height: 864)] {
              for dense in [false, true] {
                let store = try OverviewFixture.store(slice: dense ? DenseDiskMapFixture.slice() : nil)
                let host = NSHostingView(rootView: OverviewView(store: store).frame(width: size.width, height: size.height).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper))
                host.frame.size = size
                let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua); window.contentView = host
                defer { window.contentView = nil }; window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                XCTAssertFalse(SourcesFixture.views(host).contains { $0 is NSScrollView }, "The default landing pane must fit without scrolling")
                let map = try XCTUnwrap(SourcesFixture.views(host).compactMap { $0 as? DiskMapNSView }.first)
                XCTAssertGreaterThanOrEqual(map.bounds.height, 360, "The main scan should be a readable primary visualization, not a thumbnail")
                XCTAssertGreaterThanOrEqual(min(map.bounds.width, map.bounds.height), 360, "Adding a legend must preserve the map diameter")
                let surface = try XCTUnwrap(SourcesFixture.views(host).compactMap { $0 as? OverviewMapNSView }.first)
                XCTAssertEqual(surface.rows.count, dense ? 5 : 3)
                for row in surface.rows {
                    XCTAssertFalse(row.isHidden)
                    XCTAssertTrue(surface.bounds.contains(row.frame))
                    XCTAssertFalse(map.frame.intersects(row.frame), "Legend rows cannot overlap the map")
                    XCTAssertGreaterThanOrEqual(row.bounds.width, 200)
                }
                try capture(host, name: "storage-\(dense ? "dense" : "default")-\(Int(size.width))-\(appearance)")
                let labels = ["Scan location", "SampleDisk", "scanned", "Largest items", "Disk details", "free on disk at last scan", "Low at scan", "Cleanup review", "estimated", "suggestions to review", "Review suggestions", "What is taking up space", "How old the data is", "Over 3 years", "More about this scan"]
                var words = try RenderedViewText.frames(in: host, labels: labels)
                if words["estimated"] == nil, let cleanup = words["Cleanup review"] {
                    // The small caption shares a baseline with a much larger amount.
                    // A closer OCR region makes that caption readable to Vision.
                    let top = host.isFlipped ? cleanup.maxY : cleanup.minY - 64
                    let region = CGRect(x: cleanup.minX, y: top, width: 250, height: 64)
                    words["estimated"] = try RenderedViewText.frames(in: host, labels: ["estimated"], region: region)["estimated"]
                }
                for label in labels {
                    let rect = try XCTUnwrap(words[label], "Visible landing label: \(label), \(appearance), \(size), dense=\(dense)")
                    XCTAssertTrue(host.bounds.insetBy(dx: -1, dy: -1).contains(rect), label)
                }
                let headings = ["What is taking up space", "Cleanup review"]
                let edges = try RenderedHeadingPixels.topEdges(in: host, headings: headings.map { try XCTUnwrap(words[$0]) })
                XCTAssertEqual(edges[0], edges[1], accuracy: 1, "Shared heading ink: \(appearance), \(size), dense=\(dense)")
                if let directory = ProcessInfo.processInfo.environment["EBB_LANDING_RENDER_DIR"] {
                    if dense, size.width == 1292, scheme == .dark {
                        let studio = try OverviewFixture.store(slice: DenseDiskMapFixture.slice(rootName: "Studio Files", folders: [
                            "Notes", "Fonts", "Fonts in use", "Slides", "Design", "Audio", "References", "Downloads",
                            "Exports", "Archive", "Photos", "Projects"
                        ]))
                        let (workspace, workspaceWindow) = AppLibraryFixture.mount(EbbWorkspaceView(store: studio).environment(\.colorScheme, scheme),
                            size: CGSize(width: 1380, height: 900), appearance: window.appearance)
                        defer { workspaceWindow.contentView = nil }
                        let render = try XCTUnwrap(workspace.bitmapImageRepForCachingDisplay(in: workspace.bounds))
                        workspace.cacheDisplay(in: workspace.bounds, to: render)
                        try XCTUnwrap(render.representation(using: .png, properties: [:]))
                            .write(to: URL(fileURLWithPath: directory).appendingPathComponent("storage-workspace-dark.png"))
                    }
                }
              }
            }
        }
    }
    func testMissingMapShowsAUsefulRecoveryStateInsteadOfAnEndlessSpinner() throws {
        let store = try OverviewFixture.store(); store.overviewSlice = nil; store.ages = nil; store.findings = []; store.reclaimable = 0
        let (host, window) = AppLibraryFixture.mount(OverviewView(store: store).buttonStyle(EbbButtonStyle()))
        defer { window.contentView = nil }
        let labels = ["Folder map unavailable", "Browse files", "No suggestions", "No allocated file data", "More about this scan"]
        let frames = try RenderedViewText.frames(in: host, labels: labels)
        for label in labels { XCTAssertNotNil(frames[label], label) }
        XCTAssertFalse(AppLibraryFixture.views(host).contains { $0 is NSProgressIndicator || $0 is NSScrollView })
    }

    func testManualBrowseKeepsItsOwnSlotAsSuggestionsLoadOrFail() throws {
        for scheme in [ColorScheme.light, .dark] {
            for size in [CGSize(width: 1112, height: 704), CGSize(width: 1292, height: 864)] {
                let store = try OverviewFixture.store()
                func frames(for labels: [String]) throws -> [String: CGRect] {
                    let (host, window) = AppLibraryFixture.mount(OverviewView(store: store).environment(\.colorScheme, scheme), size: size)
                    defer { window.contentView = nil }
                    let frames = try RenderedViewText.frames(in: host, labels: labels)
                    for label in labels { XCTAssertTrue(host.bounds.contains(try XCTUnwrap(frames[label], label))) }
                    XCTAssertFalse(SourcesFixture.views(host).contains { $0 is NSScrollView })
                    return frames
                }
                let heading = "Cleanup review"
                let suggestions = try frames(for: [heading, "Browse files", "Review suggestions", "estimated"])
                store.liveScan.notice = .locationUnavailable("/SampleDisk")
                let savedSuggestions = try frames(for: [heading, "Browse saved map", "Review suggestions"])
                XCTAssertLessThan(try XCTUnwrap(savedSuggestions["Browse saved map"]).maxX,
                                  try XCTUnwrap(savedSuggestions["Review suggestions"]).minX)
                store.liveScan.notice = nil
                store.findings = []
                store.reclaimable = 0
                let manual = try frames(for: [heading, "Browse files", "No suggestions", "review individual files"])
                store.overviewReads[.findings] = .pending
                let pending = try frames(for: [heading, "Browse files", "Checking suggestions"])
                store.overviewReads[.findings] = .failed("Fixture read error")
                let failed = try frames(for: [heading, "Browse files", "Suggestions unavailable", "review individual files"])
                store.liveScan.notice = .locationUnavailable("/SampleDisk")
                let saved = try frames(for: [heading, "Browse saved map", "Choose a location"])
                let original = try XCTUnwrap(suggestions["Browse files"])
                XCTAssertLessThan(original.maxX, try XCTUnwrap(suggestions["Review suggestions"]).minX)
                for (result, label) in [(manual, "Browse files"), (pending, "Browse files"), (failed, "Browse files"), (saved, "Browse saved map")] {
                    let action = try XCTUnwrap(result[label])
                    XCTAssertEqual(try XCTUnwrap(result[heading]).minX, try XCTUnwrap(suggestions[heading]).minX, accuracy: 1)
                    XCTAssertEqual(action.minY, original.minY, accuracy: 1)
                    if label == "Browse files" { XCTAssertEqual(action.minX, original.minX, accuracy: 1) }
                }
            }
        }
    }
    func testStorageDoesNotDisplayMapFromADifferentRoot() throws {
        let store = try OverviewFixture.store()
        store.overviewSlice = try OverviewFixture.map(at: "/EarlierScan")
        let (host, window) = AppLibraryFixture.mount(OverviewView(store: store).buttonStyle(EbbButtonStyle()))
        defer { window.contentView = nil }
        XCTAssertFalse(AppLibraryFixture.views(host).contains { $0 is OverviewMapNSView })
        let frames = try RenderedViewText.frames(in: host, labels: ["Folder map unavailable", "Browse"])
        XCTAssertNotNil(frames["Folder map unavailable"])
        XCTAssertNotNil(frames["Browse"])
    }

    func testRecoveryDoesNotMoveSavedResultsOrAddAnOuterScroller() throws {
        let size = CGSize(width: 1112, height: 704)
        let store = try OverviewFixture.store()
        func mount() -> (NSHostingView<some View>, NSWindow) {
            AppLibraryFixture.mount(OverviewView(store: store).buttonStyle(EbbButtonStyle()), size: size)
        }
        let (normal, normalWindow) = mount()
        defer { normalWindow.contentView = nil }
        store.liveScan.notice = .locationUnavailable("/Volumes/Travel Vault")
        let (recovery, recoveryWindow) = mount()
        defer { recoveryWindow.contentView = nil }
        let anchors = ["SampleDisk", "scanned", "Largest items", "Cleanup review", "More about this scan"]
        let before = try RenderedViewText.frames(in: normal, labels: anchors)
        let after = try RenderedViewText.frames(in: recovery, labels: anchors + ["Showing saved scan", "Choose a location"])
        for anchor in anchors {
            let original = try XCTUnwrap(before[anchor], anchor)
            let final = try XCTUnwrap(after[anchor], anchor)
            XCTAssertEqual(original.minX, final.minX, accuracy: 1, anchor)
            XCTAssertEqual(original.minY, final.minY, accuracy: 1, anchor)
        }
        XCTAssertNotNil(after["Showing saved scan"])
        XCTAssertLessThan(try XCTUnwrap(after["Choose a location"]).maxY, try XCTUnwrap(after["SampleDisk"]).minY)
        XCTAssertFalse(SourcesFixture.views(recovery).contains { $0 is NSScrollView })
    }

    func testLongSavedLocationKeepsScanScopeAndDiskCapacityReadable() throws {
        let longName = "Studio Archive – Original deliverables 東京 " + String(repeating: "ProjectArchive", count: 10) + " Final 2026"
        for scheme in [ColorScheme.light, .dark] {
            let store = try OverviewFixture.store(slice: DenseDiskMapFixture.slice(rootName: longName))
            store.liveScan.notice = .locationUnavailable(try XCTUnwrap(store.status?.last?.root))
            let (host, window) = AppLibraryFixture.mount(OverviewView(store: store)
                .foregroundStyle(EbbTheme.ink).background(EbbTheme.paper).environment(\.colorScheme, scheme),
                size: CGSize(width: 1112, height: 704), appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            try capture(host, name: "storage-long-saved-\(scheme == .dark ? "dark" : "light")")
            let words = try RenderedViewText.frames(in: host, labels: ["Showing saved scan", "Choose a location", "scanned", "free on disk at last scan", "Disk details"])
            let scope = try XCTUnwrap(words["scanned"])
            let capacity = try XCTUnwrap(words["free on disk at last scan"])
            XCTAssertLessThan(scope.maxX, capacity.minX)
            XCTAssertLessThan(try XCTUnwrap(words["Choose a location"]).maxX, capacity.minX)
            XCTAssertNotNil(words["Disk details"])
            XCTAssertNotNil(words["Showing saved scan"])
            XCTAssertFalse(SourcesFixture.views(host).contains { $0 is NSScrollView })
        }
    }

    private func capture(_ view: NSView, name: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["EBB_LANDING_RENDER_DIR"] else { return }
        let bitmap = try XCTUnwrap(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        view.cacheDisplay(in: view.bounds, to: bitmap)
        let file = URL(fileURLWithPath: directory).appendingPathComponent(name + ".png")
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: file)
    }

    func testExpandedOptionalScanDetailsStillHaveAScroller() throws {
        let host = NSHostingView(rootView: OverviewView(store: try OverviewFixture.store(), showDetails: true).frame(width: 1112, height: 704))
        host.frame.size = CGSize(width: 1112, height: 704)
        let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false); window.contentView = host
        defer { window.contentView = nil }; host.layoutSubtreeIfNeeded()
        XCTAssertTrue(SourcesFixture.views(host).contains { $0 is NSScrollView })
    }
}
