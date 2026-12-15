import AppKit
import EbbCore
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
                let labels = ["Scan location", "SampleDisk", "scanned", "Largest items", "Disk details", "free on disk at last scan", "Low at scan", "Cleanup suggestions", "estimated", "See suggestions", "What is taking up space", "How old the data is", "Over 3 years", "What changed since the previous scan"]
                var words = try RenderedViewText.frames(in: host, labels: labels)
                if words["estimated"] == nil, let cleanup = words["Cleanup suggestions"] {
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
                let headings = ["What is taking up space", "Cleanup suggestions"]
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
        let labels = ["Folder map unavailable", "Browse files", "No suggestions", "No allocated file data", "What changed since the previous scan"]
        let frames = try RenderedViewText.frames(in: host, labels: labels)
        for label in labels { XCTAssertNotNil(frames[label], label) }
        XCTAssertFalse(AppLibraryFixture.views(host).contains { $0 is NSProgressIndicator || $0 is NSScrollView })
    }

    func testManualBrowseKeepsItsOwnSlotAsSuggestionsLoadOrFail() throws {
        for scheme in [ColorScheme.light, .dark] {
            for size in [CGSize(width: 1112, height: 704), CGSize(width: 1292, height: 864)] {
                let store = try OverviewFixture.store()
                let heading = "Cleanup suggestions"
                func measure(_ browse: String, other labels: [String], estimate: Bool = false) throws -> (text: [String: CGRect], browseTop: CGFloat) {
                    let (host, window) = AppLibraryFixture.mount(OverviewView(store: store).environment(\.colorScheme, scheme),
                        size: size, appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
                    defer { window.contentView = nil }
                    let labels = [heading, browse] + labels
                    let frames = try RenderedViewText.frames(in: host, labels: labels)
                    for label in labels { XCTAssertTrue(host.bounds.contains(try XCTUnwrap(frames[label], label))) }
                    XCTAssertFalse(SourcesFixture.views(host).contains { $0 is NSScrollView })
                    let header = try XCTUnwrap(frames[heading])
                    if estimate {
                        let estimateArea = CGRect(x: header.minX - 4, y: header.maxY,
                            width: host.bounds.maxX - header.minX - 8, height: 56)
                        let estimateText = try RenderedViewText.frames(in: host, labels: ["estimated"], region: estimateArea)
                        XCTAssertTrue(estimateArea.contains(try XCTUnwrap(estimateText["estimated"])))
                    }
                    let button = try XCTUnwrap(frames[browse])
                    // Vision can vary the word box with unrelated changes elsewhere in the window.
                    // Measure the rendered label itself for both position checks.
                    let ink = try RenderedViewPixels.inkBounds(in: host, region: button.insetBy(dx: -6, dy: -2))
                    var measured = frames
                    measured[browse] = ink
                    return (measured, ink.minY)
                }
                let suggestions = try measure("Browse files", other: ["See suggestions", "Large files"], estimate: true)
                store.liveScan.notice = .locationUnavailable("/SampleDisk")
                let savedSuggestions = try measure("Browse saved map", other: ["View suggestions"]).text
                XCTAssertLessThan(try XCTUnwrap(savedSuggestions["Browse saved map"]).maxX,
                                  try XCTUnwrap(savedSuggestions["View suggestions"]).minX)
                store.liveScan.notice = nil
                store.findings = []
                store.reclaimable = 0
                let manual = try measure("Browse files", other: ["No suggestions", "review individual files"])
                store.overviewReads[.findings] = .pending
                let pending = try measure("Browse files", other: ["Checking suggestions"])
                store.overviewReads[.findings] = .failed("Fixture read error")
                let failed = try measure("Browse files", other: ["Suggestions unavailable", "review individual files"])
                store.liveScan.notice = .locationUnavailable("/SampleDisk")
                let saved = try measure("Browse saved map", other: ["Choose a location"])
                let original = try XCTUnwrap(suggestions.text["Browse files"])
                XCTAssertLessThan(original.maxX, try XCTUnwrap(suggestions.text["See suggestions"]).minX)
                for (result, label) in [(manual, "Browse files"), (pending, "Browse files"), (failed, "Browse files"), (saved, "Browse saved map")] {
                    let action = try XCTUnwrap(result.text[label])
                    XCTAssertEqual(try XCTUnwrap(result.text[heading]).minX, try XCTUnwrap(suggestions.text[heading]).minX, accuracy: 3)
                    XCTAssertEqual(result.browseTop, suggestions.browseTop, accuracy: 1)
                    if label == "Browse files" { XCTAssertEqual(action.minX, original.minX, accuracy: 2) }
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

    func testSelectedDraftFitsAlongsideBrowseAndSuggestions() throws {
        for scheme in [ColorScheme.light, .dark] {
            for size in [CGSize(width: 1112, height: 704), CGSize(width: 1292, height: 864)] {
                let store = try OverviewFixture.store()
                let suggestions = store.findings
                let scan = try XCTUnwrap(store.status?.last)
                store.acceptCleanupFindings(.init(findings: [], scanId: scan.id), includesIgnored: false)
                store.selectedPaths = ["/SampleDisk/Projects/Review Copy.mov"]
                let (host, window) = AppLibraryFixture.mount(OverviewView(store: store)
                    .foregroundStyle(EbbTheme.ink).background(EbbTheme.paper).environment(\.colorScheme, scheme),
                    size: size, appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
                defer { window.contentView = nil }
                let anchors = ["Cleanup suggestions", "How old the data is", "Browse files", "Review selected"]
                let single = try RenderedViewText.frames(in: host, labels: anchors + ["1 item selected", "1 from Browse", "No suggestions"])
                let browseRect = try XCTUnwrap(single["Browse files"]).insetBy(dx: -1, dy: -1)
                let browsePixels = try RenderedViewPixels.bytes(in: host, region: browseRect)
                XCTAssertNotNil(single["1 item selected"])
                XCTAssertNotNil(single["1 from Browse"])
                XCTAssertNil(single["No suggestions"])
                XCTAssertLessThan(try XCTUnwrap(single["Browse files"]).maxX, try XCTUnwrap(single["Review selected"]).minX)

                store.acceptCleanupFindings(.init(findings: suggestions, scanId: scan.id), includesIgnored: false)
                store.selectedFindings = [try XCTUnwrap(suggestions.first(where: \.canReview)).id]
                store.selectedPaths = FilePathSet((0..<12_500).map { "/SampleDisk/Projects/Deliverable-\($0).mov" })
                host.layoutSubtreeIfNeeded()
                let total = "Selected:"
                let sources = ["\(12_500.formatted()) from Browse", "1 suggestion", "All suggestions"]
                let mixed = try RenderedViewText.frames(in: host, labels: anchors + [total] + sources)
                for label in anchors + [total] + sources {
                    XCTAssertTrue(host.bounds.contains(try XCTUnwrap(mixed[label], label)))
                }
                // Vision can include the adjacent list symbol in the recognized word box.
                XCTAssertEqual(try RenderedViewPixels.bytes(in: host, region: browseRect), browsePixels)
                for label in anchors where label != "Browse files" {
                    let before = try XCTUnwrap(single[label])
                    let after = try XCTUnwrap(mixed[label])
                    XCTAssertEqual(before.minX, after.minX, accuracy: 3, label)
                    XCTAssertEqual(before.minY, after.minY, accuracy: 2, label)
                }
                XCTAssertLessThan(try XCTUnwrap(mixed["Cleanup suggestions"]).maxX, try XCTUnwrap(mixed["All suggestions"]).minX)
                XCTAssertLessThan(try XCTUnwrap(mixed["All suggestions"]).maxY, try XCTUnwrap(mixed["1 suggestion"]).minY)
                XCTAssertLessThan(try XCTUnwrap(mixed["1 suggestion"]).maxY, try XCTUnwrap(mixed["Review selected"]).minY)
                XCTAssertFalse(SourcesFixture.views(host).contains { $0 is NSScrollView })
            }
        }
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
        let anchors = ["SampleDisk", "scanned", "Largest items", "Cleanup suggestions", "What changed since the previous scan"]
        let before = try RenderedViewText.frames(in: normal, labels: anchors)
        let after = try RenderedViewText.frames(in: recovery, labels: anchors + ["Showing saved scan", "Choose a location", "Browse files", "Browse saved map", "Check connection"])
        for anchor in anchors {
            let original = try XCTUnwrap(before[anchor], anchor)
            let final = try XCTUnwrap(after[anchor], anchor)
            XCTAssertEqual(original.minX, final.minX, accuracy: 1, anchor)
            XCTAssertEqual(original.minY, final.minY, accuracy: 1, anchor)
        }
        XCTAssertNotNil(after["Showing saved scan"])
        XCTAssertNotNil(after["Browse files"])
        XCTAssertNil(after["Browse saved map"])
        XCTAssertNil(after["Check connection"])
        XCTAssertLessThan(try XCTUnwrap(after["Choose a location"]).maxY, try XCTUnwrap(after["SampleDisk"]).minY)
        XCTAssertFalse(SourcesFixture.views(recovery).contains { $0 is NSScrollView })
    }

    func testLongSavedLocationKeepsScanScopeAndDiskCapacityReadable() throws {
        let longName = "Studio Archive – Original deliverables 東京 " + String(repeating: "ProjectArchive", count: 10) + " Final 2026"
        for scheme in [ColorScheme.light, .dark] {
            let store = try OverviewFixture.store(slice: DenseDiskMapFixture.slice(rootName: longName))
            store.engineCapabilities.insert("bound-scan-root-v1")
            store.liveScan.savedLocationIssue = .unavailable(try XCTUnwrap(store.status?.last?.root))
            let (host, window) = AppLibraryFixture.mount(OverviewView(store: store)
                .foregroundStyle(EbbTheme.ink).background(EbbTheme.paper).environment(\.colorScheme, scheme),
                size: CGSize(width: 1112, height: 704), appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            try capture(host, name: "storage-long-saved-\(scheme == .dark ? "dark" : "light")")
            let words = try RenderedViewText.frames(in: host, labels: ["Showing saved scan", "Choose a location", "Check connection", "Browse saved map", "scanned", "free on disk at last scan", "Disk details"])
            let scope = try XCTUnwrap(words["scanned"])
            let capacity = try XCTUnwrap(words["free on disk at last scan"])
            XCTAssertLessThan(scope.maxX, capacity.minX)
            XCTAssertLessThan(try XCTUnwrap(words["Choose a location"]).maxX, capacity.minX)
            let retry = try XCTUnwrap(words["Check connection"])
            XCTAssertLessThan(try XCTUnwrap(words["Choose a location"]).maxX, retry.minX)
            XCTAssertLessThan(retry.maxX, capacity.minX)
            XCTAssertNotNil(words["Browse saved map"])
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

    func testScanDetailsShowTheirFirstResultAndKeepLongComparisonsInTheirOwnScroller() throws {
        for (scheme, width) in [(ColorScheme.light, 1112), (.dark, 1112), (.dark, 1440)] {
            let size = CGSize(width: width, height: 704)
            let store = try OverviewFixture.store()
            let scan = try XCTUnwrap(store.status?.last)
            let prior = Meta(id: "earlier", time: "2026-11-14T12:00:00Z", root: scan.root)
            store.latestDiff = DiffResponse(from: prior, to: scan, changes: (1...40).map { row in
                let folder = row == 1 ? "First changed folder" : row == 2 ? "Second changed folder" :
                    row == 3 ? String(repeating: "Long folder name ", count: 12) : "Archive folder \(row)"
                return Change(path: scan.root + "/" + folder, after: 50_000_000, delta: 50_000_000)
            })
            let (host, window) = AppLibraryFixture.mount(OverviewView(store: store, showDetails: true)
                .foregroundStyle(EbbTheme.ink).background(EbbTheme.paper).environment(\.colorScheme, scheme),
                size: size, appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
            defer { window.contentView = nil }
            let labels = ["Back to Storage", "Scan details", "Cleanup by kind", "Since the previous scan",
                          "Open History", "First changed folder", "Second changed folder", "50 MB"]
            let words = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels { XCTAssertTrue(host.bounds.contains(try XCTUnwrap(words[label], label))) }
            XCTAssertLessThan(try XCTUnwrap(words["Cleanup by kind"]).maxX, try XCTUnwrap(words["Since the previous scan"]).minX)
            XCTAssertLessThan(try XCTUnwrap(words["Since the previous scan"]).maxY, try XCTUnwrap(words["First changed folder"]).minY)
            XCTAssertLessThan(try XCTUnwrap(words["First changed folder"]).maxY, try XCTUnwrap(words["Second changed folder"]).minY)
            let scroll = try XCTUnwrap(SourcesFixture.views(host).compactMap { $0 as? NSScrollView }.first)
            let frame = scroll.convert(scroll.bounds, to: host)
            XCTAssertLessThan(frame.width, host.bounds.width)
            XCTAssertGreaterThanOrEqual(frame.maxX - (try XCTUnwrap(words["50 MB"])).maxX, 16)
            XCTAssertGreaterThanOrEqual(frame.maxX, host.bounds.maxX - 34)
            let scroller = try XCTUnwrap(scroll.verticalScroller)
            let track = scroller.convert(scroller.bounds, to: host)
            XCTAssertGreaterThanOrEqual(track.minX, try XCTUnwrap(words["50 MB"]).maxX)
            XCTAssertGreaterThanOrEqual(track.maxX, frame.maxX - 2)
            XCTAssertGreaterThan(try XCTUnwrap(scroll.documentView).frame.height, scroll.contentSize.height)
            XCTAssertTrue(SourcesFixture.views(host).contains { $0 is OverviewMapNSView }, "The map stays mounted behind details")
            XCTAssertEqual(window.contentView?.bounds.size, size)
            let name = width == 1112 ? (scheme == .dark ? "dark" : "light") : "wide"
            try capture(host, name: "storage-scan-details-\(name)")
            scroll.contentView.scroll(to: CGPoint(x: 0, y: 140))
            scroll.reflectScrolledClipView(scroll.contentView)
            host.layoutSubtreeIfNeeded()
            XCTAssertGreaterThan(scroll.contentView.bounds.minY, 0)
            XCTAssertEqual(scroller.convert(scroller.bounds, to: host).maxX, track.maxX, accuracy: 1)
        }
    }

    func testScanDetailsSeparateCurrentCoverageFromTheComparisonWithoutMovingItsHeading() throws {
        let size = CGSize(width: 1112, height: 704)
        for scheme in [ColorScheme.light, .dark] {
            let store = try OverviewFixture.store()
            let original = try XCTUnwrap(store.status?.last)
            let to = Meta(id: original.id, time: original.time, root: original.root, scanned: original.scanned,
                onlineOnly: .init(files: 0, folders: 1), readCoverage: .init(skipped: 2))
            let from = Meta(id: "earlier", time: "2026-11-14T12:00:00Z", root: to.root,
                readCoverage: .init(skipped: 0, earlier: true))
            store.status = Status(version: "0.8.448", scan: .init(running: false), last: to, defaultRoot: to.root,
                fullDiskAccess: true, access: .init(kind: "full"), askAvailable: false, sandboxed: true)
            let changes = (1...40).map { row in
                Change(path: to.root + "/Project \(row)", before: 50_000_000, delta: -50_000_000)
            }
            let anchors = ["Back to Storage", "Since the previous scan", "Open History", "Limited scan coverage", "2 read issues", "1 folder online-only"]
            func measure(_ phase: OverviewReadPhase, _ diff: DiffResponse?) throws -> Data {
                store.overviewReads[.comparison] = phase
                store.latestDiff = diff
                let (host, window) = AppLibraryFixture.mount(OverviewView(store: store, showDetails: true)
                    .foregroundStyle(EbbTheme.ink).background(EbbTheme.paper).environment(\.colorScheme, scheme),
                    size: size, appearance: NSAppearance(named: scheme == .dark ? .darkAqua : .aqua))
                defer { window.contentView = nil }
                let warning = phase == .ready ? ["Both scans had gaps", "Available files may differ between scans", "Project 1"] : ["Comparing scans"]
                let words = try RenderedViewText.frames(in: host, labels: anchors + warning)
                for label in anchors + warning {
                    XCTAssertTrue(host.bounds.insetBy(dx: -1, dy: -1).contains(try XCTUnwrap(words[label], label)))
                }
                if phase == .ready {
                    let scrollers = SourcesFixture.views(host).compactMap { $0 as? NSScrollView }
                    XCTAssertEqual(scrollers.count, 1)
                    let scroll = try XCTUnwrap(scrollers.first)
                    XCTAssertGreaterThan(scroll.contentSize.height, 260)
                    XCTAssertLessThan(scroll.convert(scroll.bounds, to: host).maxY, try XCTUnwrap(words["Both scans had gaps"]).minY)
                    try capture(host, name: "storage-scan-details-coverage-\(scheme == .dark ? "dark" : "light")")
                }
                // Compare the actual fixed header and both card headings. Vision
                // can include the condition icon or misplace a multiline box.
                let headerHeight: CGFloat = 150
                let header = CGRect(x: 0, y: host.isFlipped ? 0 : size.height - headerHeight,
                    width: size.width, height: headerHeight)
                return try RenderedViewPixels.bytes(in: host, region: header)
            }
            let pending = try measure(.pending, nil)
            let loaded = try measure(.ready, DiffResponse(from: from, to: to, changes: changes))
            XCTAssertTrue(pending == loaded, "Loading the comparison must keep the header and its controls stationary")
        }
    }
}
