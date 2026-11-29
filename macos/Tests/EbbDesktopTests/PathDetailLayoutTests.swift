import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class PathDetailLayoutTests: XCTestCase {
    func testAgeLoadingEmptyAndFailureReserveTheSameSpaceForContentBelow() throws {
        let empty = try JSONDecoder().decode(AgeDistribution.self, from: Data("{\"path\":\"/SampleDisk\",\"buckets\":[]}".utf8))
        for phase: PathAgePhase in [.loading, .loaded(empty), .failed("File ages could not be read. Try again.")] {
            let state = PathDetailState()
            state.ages = phase
            let host = NSHostingView(rootView: PathFolderAnalysis(state: state, client: nil, path: "/SampleDisk").frame(width: 440))
            XCTAssertEqual(host.fittingSize.height, 257, accuracy: 1, "Loading or retrying a graph must not move content below it")
        }
    }

    func testFileFolderLoadingAndErrorsKeepTheSameNativePanelBounds() throws {
        let file = FileItem(path: "/SampleDisk/Downloads/Setup.dmg", name: "Setup.dmg", kind: "file", alloc: 7_340_032, bytes: 7_340_032, files: 1, modified: 1_794_613_234)
        let longName = String(repeating: "Müşteri arşivi — 東京 ☾ ", count: 16) + ".zip"
        let longFile = FileItem(path: "/SampleDisk/Projects/" + longName, name: longName, kind: "file", alloc: .max, bytes: 0, files: 1, modified: 0, note: "Keep the original archive until the client confirms delivery.")
        let folder = FileItem(path: "/SampleDisk/Projects", name: "Projects", kind: "dir", alloc: 73_400_320, bytes: 60_000_000, files: 14_782, modified: 1_794_613_234)
        let finding = FindingView(id: "cache", ruleId: "cache", title: "App-generated files that can be rebuilt", category: "cache", safety: "regenerable", bytes: 4096, alloc: 4096, why: "This app recreates these files when needed.", impact: "The next launch can take longer.")
        let ageData = Data("{\"path\":\"/SampleDisk/Projects\",\"buckets\":[{\"label\":\"Last 24 hours\",\"days\":1,\"bytes\":4096},{\"label\":\"1–7 days\",\"days\":7,\"bytes\":50000000},{\"label\":\"1–4 weeks\",\"days\":30,\"bytes\":8000000},{\"label\":\"1–6 months\",\"days\":180,\"bytes\":4000000},{\"label\":\"6–12 months\",\"days\":365,\"bytes\":2000000},{\"label\":\"Over a year\",\"days\":0,\"bytes\":1000000}]}".utf8)
        let ages = try JSONDecoder().decode(AgeDistribution.self, from: ageData)
        let fixtures: [(String, PathDetailPhase, PathAgePhase)] = [
            ("file", .loaded(PathExplanation(item: file)), .idle),
            ("long-file", .loaded(PathExplanation(item: longFile)), .idle),
            ("folder", .loaded(PathExplanation(item: folder, findings: [finding], biggest: [file])), .loaded(ages)),
            ("age-error", .loaded(PathExplanation(item: folder)), .failed("The scan is no longer available. Run a new scan to read file ages.")),
            ("loading", .loading, .idle),
            ("error", .failed("This file is no longer in the scan. Check its location and scan again."), .idle),
            ("disconnected", .unavailable, .idle)
        ]
        for (fixture, phase, agePhase) in fixtures {
            for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
                for layout in [PathDetailLayout.file, .standard] {
                    let state = PathDetailState()
                    state.phase = phase; state.ages = agePhase
                    let panel = PathDetailPanel(store: EbbStore(), state: state, path: phase.details?.item.path ?? file.path, layout: layout, dismiss: {}, retry: {})
                    let host = NSHostingView(rootView: panel.frame(width: layout.size.width, height: layout.size.height)
                        .environment(\.colorScheme, scheme).background(Color(nsColor: .windowBackgroundColor)))
                    let size = host.fittingSize
                    XCTAssertEqual(size.width, layout.size.width, accuracy: 1, fixture)
                    XCTAssertEqual(size.height, layout.size.height, accuracy: 1, fixture)
                    host.frame = CGRect(origin: .zero, size: size)
                    let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                    window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua)
                    window.contentView = host
                    defer { window.contentView = nil }
                    window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                    if layout == .file && ["file", "long-file"].contains(fixture) {
                        let scrolls = AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }
                        XCTAssertFalse(scrolls.isEmpty, "Measure the actual detail viewport")
                        for scroll in scrolls {
                            let document = try XCTUnwrap(scroll.documentView)
                            XCTAssertLessThanOrEqual(document.frame.height, scroll.contentView.bounds.height + 1, "Basic file metadata and a short existing note should fit without scrolling")
                            XCTAssertLessThanOrEqual(document.frame.width, scroll.contentView.bounds.width + 1, "File detail must not overflow horizontally")
                        }
                    }
                    if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                        let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                        host.cacheDisplay(in: host.bounds, to: rep)
                        let data = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
                        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
                        try data.write(to: URL(fileURLWithPath: directory).appendingPathComponent("path-detail-\(fixture)-\(appearance)-\(layout == .file ? "compact" : "standard").png"))
                    }
                }
            }
        }
    }

    func testMountedFileTransitionsKeepHeaderAndCleanupActionInPlace() throws {
        let item = FileItem(path: "/SampleDisk/Archive.zip", name: "Archive.zip", kind: "file", alloc: 7_340_032, bytes: 6_000_000, files: 1, modified: 1_794_613_234)
        for dark in [false, true] {
            let store = EbbStore(), state = PathDetailState()
            state.phase = .loaded(PathExplanation(item: item))
            let panel = PathDetailPanel(store: store, state: state, path: item.path, layout: .file, dismiss: {}, retry: {})
                .environment(\.colorScheme, dark ? .dark : .light)
            let (host, window) = AppLibraryFixture.mount(panel, size: PathDetailLayout.file.size)
            window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            defer { window.contentView = nil }
            host.layoutSubtreeIfNeeded()
            let initial = try RenderedViewText.frames(in: host, labels: [item.name, "Add to cleanup", "Add a note", "Last modified", "Estimated reclaimable", "Show in Finder", "Copy location"])
            XCTAssertNotNil(initial[item.name])
            XCTAssertNotNil(initial["Add to cleanup"])
            let titleRegion = CGRect(x: 84, y: 12, width: 260, height: 39)
            let titlePixels = try pixels(in: host, rect: titleRegion)
            // A basic file's useful content fits without first-open scrolling.
            for label in ["Add a note", "Last modified", "Estimated reclaimable", "Copy location"] {
                XCTAssertTrue(host.bounds.contains(try XCTUnwrap(initial[label], label)))
            }
            let leftColumn = CGRect(x: 0, y: 0, width: host.bounds.midX, height: host.bounds.height)
            let location = try XCTUnwrap(RenderedViewText.frames(in: host, labels: ["Location"], region: leftColumn)["Location"])
            let copy = try XCTUnwrap(initial["Copy location"])
            XCTAssertLessThan(location.maxX, copy.minX)
            XCTAssertEqual(location.midY, copy.midY, accuracy: 3)
            let modified = try XCTUnwrap(initial["Last modified"])
            let initialAction = try XCTUnwrap(initial["Add to cleanup"])
            let direction: CGFloat = host.isFlipped ? 1 : -1
            XCTAssertGreaterThan(direction * (modified.midY - location.midY), 20)
            XCTAssertGreaterThan(direction * (initialAction.midY - modified.midY), 20,
                                 "A cleanup decision should follow the file identity and disk information")
            for phase in [PathDetailPhase.loading, .failed("The scan changed. Read these details again."), .unavailable, .loaded(PathExplanation(item: item))] {
                state.phase = phase
                host.layoutSubtreeIfNeeded()
                XCTAssertEqual(host.fittingSize, PathDetailLayout.file.size)
                XCTAssertEqual(try pixels(in: host, rect: titleRegion), titlePixels,
                               "The title's painted region must not move during detail state changes")
            }
            store.togglePath(item.path)
            store.selectedPaths.insert("/SampleDisk/Another.zip")
            store.selectedFindings.insert("cache")
            host.layoutSubtreeIfNeeded()
            let selected = try RenderedViewText.frames(in: host, labels: ["Remove from cleanup", "Review 3 selected", "Show in Finder"])
            let primary = try XCTUnwrap(selected["Review 3 selected"])
            let remove = try XCTUnwrap(selected["Remove from cleanup"])
            let reveal = try XCTUnwrap(selected["Show in Finder"])
            let add = try XCTUnwrap(initial["Add to cleanup"])
            let initialReveal = try XCTUnwrap(initial["Show in Finder"])
            XCTAssertEqual(host.fittingSize, PathDetailLayout.file.size)
            XCTAssertEqual(try pixels(in: host, rect: titleRegion), titlePixels)
            // OCR reports the ink rather than the control frame and can vary
            // by a pixel around glyphs rendered in a changed window state.
            XCTAssertEqual(reveal.midX, initialReveal.midX, accuracy: 3)
            XCTAssertEqual(reveal.midY, initialReveal.midY, accuracy: 3)
            XCTAssertEqual(primary.midX, add.midX, accuracy: 3)
            XCTAssertEqual(primary.midY, add.midY, accuracy: 2)
            XCTAssertGreaterThan(abs(reveal.midY - remove.midY), 30)
            XCTAssertLessThan(remove.maxX, primary.minX)
        }
    }

    func testCopyLocationPreservesTheRecordedPath() {
        let path = "/Studio Review/Arşiv 東京/Archive with spaces.pdf"
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        for showsFullPath in [false, true] {
            PathDetailLocation(path: path, showsFullPath: showsFullPath).copy(to: pasteboard)
            XCTAssertEqual(pasteboard.string(forType: .string), path)
            pasteboard.clearContents()
        }
    }

    func testMixedCleanupScopeAndRecoveryFitWithoutMovingTheReviewAction() throws {
        let root = "/Owned samples"
        let item = FileItem(path: root + "/Final delivery — Arşiv 東京.pdf", name: "Final delivery — Arşiv 東京.pdf",
                            kind: "file", alloc: 7_340_032, bytes: 7_340_032, files: 1, modified: 1_794_613_234)
        for (scheme, appearance) in [(ColorScheme.light, NSAppearance.Name.aqua), (.dark, .darkAqua)] {
            let store = EbbStore(), state = PathDetailState()
            store.connection = .ready(try EbbClient(baseURL: XCTUnwrap(URL(string: "http://127.0.0.1:47439/api/v1")), token: "layout-only"))
            store.status = Status(version: "1.0.0", scan: .init(running: false),
                last: Meta(id: "owned", time: "2026-11-25T00:00:00Z", root: root, scanned: item.alloc, files: 2),
                defaultRoot: root, fullDiskAccess: true, access: .init(kind: "full"), askAvailable: false, sandboxed: true)
            store.findingsState.read = .init(revision: store.resultsRevision, scanID: "owned")
            state.phase = .loaded(PathExplanation(item: item))
            store.selectedPaths = [item.path, root + "/Other.pdf"]
            store.selectedFindings = ["cache"]
            let panel = PathDetailPanel(store: store, state: state, path: item.path, layout: .file, dismiss: {}, retry: {})
                .environment(\.colorScheme, scheme)
            let (host, window) = AppLibraryFixture.mount(panel, size: PathDetailLayout.file.size, appearance: NSAppearance(named: appearance))
            defer { window.contentView = nil }
            let action = "Review 3 selected"
            let ready = try RenderedViewText.frames(in: host, labels: ["2 Browse items", "1 cleanup suggestion", action, "Copy location"])
            XCTAssertNotNil(ready["2 Browse items"])
            XCTAssertNotNil(ready["1 cleanup suggestion"])
            let initial = try XCTUnwrap(ready[action])
            let location = try XCTUnwrap(ready["Copy location"])
            try captureCleanupScope(host, appearance: appearance, phase: "ready")
            store.findingsState.read.error = "Selected suggestions could not be checked."
            host.layoutSubtreeIfNeeded()
            let failed = try RenderedViewText.frames(in: host, labels: ["Recheck selected suggestions in Clean up", action, "Copy location"])
            XCTAssertNotNil(failed["Recheck selected suggestions in Clean up"])
            XCTAssertEqual(try XCTUnwrap(failed[action]).midY, initial.midY, accuracy: 2)
            XCTAssertEqual(try XCTUnwrap(failed["Copy location"]).midY, location.midY, accuracy: 2)
            XCTAssertEqual(host.fittingSize, PathDetailLayout.file.size)
            try captureCleanupScope(host, appearance: appearance, phase: "recheck")
            store.findingsState.read.error = nil
            host.layoutSubtreeIfNeeded()
            XCTAssertNotNil(try RenderedViewText.frames(in: host, labels: ["1 cleanup suggestion"])["1 cleanup suggestion"])
        }
    }

    func testCompactUnselectedDetailSeparatesAddingThisFileFromReviewingExistingItems() throws {
        let root = "/Volumes/Éditorial 東京"
        let name = "Final delivery — Production Review v12 (approved by client).pdf"
        let item = FileItem(path: root + "/Collections/International Editorial Archive/" + name, name: name, kind: "file",
                            alloc: 5_242_880, bytes: 4_194_304, files: 1, modified: 1_794_613_234)
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            let store = EbbStore(), state = PathDetailState()
            store.selectedPaths = [root + "/Prior.mov"]
            state.phase = .loaded(.init(item: item))
            let panel = PathDetailPanel(store: store, state: state, path: item.path, layout: .file, dismiss: {}, retry: {})
                .environment(\.colorScheme, appearance == .darkAqua ? .dark : .light)
            let (host, window) = AppLibraryFixture.mount(panel, size: CGSize(width: 560, height: 408), appearance: NSAppearance(named: appearance))
            defer { window.contentView = nil }
            let action = "Review 1 selected"
            let labels = ["1 Browse item selected", action, "Add this file", "Show in Finder", "Copy location"]
            let before = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels {
                XCTAssertTrue(host.bounds.contains(try XCTUnwrap(before[label], label)))
            }
            XCTAssertLessThan(try XCTUnwrap(before["Add this file"]).maxX, try XCTUnwrap(before[action]).minX)
            try captureCleanupScope(host, appearance: appearance, phase: "existing-draft")
            store.selectedPaths.insert(item.path)
            host.layoutSubtreeIfNeeded()
            let after = try RenderedViewText.frames(in: host, labels: ["Review 2 selected", "Remove from cleanup", "Copy location"])
            XCTAssertNotNil(after["Remove from cleanup"])
            XCTAssertEqual(try XCTUnwrap(after["Review 2 selected"]).midY, try XCTUnwrap(before[action]).midY, accuracy: 2)
            XCTAssertEqual(try XCTUnwrap(after["Copy location"]).midY, try XCTUnwrap(before["Copy location"]).midY, accuracy: 2)
        }
    }

    private func captureCleanupScope(_ host: NSView, appearance: NSAppearance.Name, phase: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] else { return }
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        let mode = appearance == .darkAqua ? "dark" : "light"
        let path = URL(fileURLWithPath: directory).appendingPathComponent("path-detail-review-\(phase)-\(mode).png")
        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: path)
    }

    func testProtectedFileShowsTheReasonAtTheCleanupDecision() throws {
        let name = "Arşiv 東京 — Final delivery 2026-11-25 (approved).zip"
        let item = FileItem(path: "/SampleDisk/MEGA/Projects/" + name, name: name, kind: "file",
            alloc: 7_340_032, bytes: 7_340_032, files: 1, modified: 1_794_613_234, cloudProtected: true)
        for (scheme, appearance) in [(ColorScheme.light, NSAppearance.Name.aqua), (.dark, .darkAqua)] {
            let store = EbbStore(), state = PathDetailState()
            state.phase = .loaded(PathExplanation(item: item))
            let panel = PathDetailPanel(store: store, state: state, path: item.path, layout: .file, dismiss: {}, retry: {})
                .environment(\.colorScheme, scheme)
            let (host, window) = AppLibraryFixture.mount(panel, size: PathDetailLayout.file.size, appearance: NSAppearance(named: appearance))
            defer { window.contentView = nil }
            let labels = ["Cloud location", "Add to cleanup", "Show in Finder", "Remove from cleanup", "Review 2 selected"]
            let initial = try RenderedViewText.frames(in: host, labels: labels)
            XCTAssertNotNil(initial["Cloud location"])
            XCTAssertNotNil(initial["Show in Finder"])
            XCTAssertNil(initial["Add to cleanup"])
            store.togglePath(item.path, isProtected: true)
            XCTAssertTrue(store.selectedPaths.isEmpty)

            store.selectedPaths = [item.path, "/elsewhere/keep"]
            host.layoutSubtreeIfNeeded()
            let selected = try RenderedViewText.frames(in: host, labels: labels)
            XCTAssertNotNil(selected["Cloud location"])
            XCTAssertNotNil(selected["Remove from cleanup"])
            XCTAssertNil(selected["Add to cleanup"])
            XCTAssertNil(selected["Review 2 selected"])
            store.togglePath(item.path, isProtected: true)
            XCTAssertEqual(store.selectedPaths, ["/elsewhere/keep"])
            XCTAssertEqual(host.fittingSize, PathDetailLayout.file.size)
        }
    }

    func testFolderRuleExplanationAndActionsFitWithALongName() throws {
        let name = String(repeating: "Arşiv-東京-Benachrichtigungen", count: 5)
        let item = FileItem(path: "/SampleDisk/Projects/" + name, name: name, kind: "dir",
            alloc: 7_340_032, bytes: 7_340_032, files: 1, modified: 1_794_613_234, ruleProtection: "contains-rule")
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            let store = EbbStore(), state = PathDetailState()
            state.phase = .loaded(PathExplanation(item: item))
            store.selectedPaths.insert(item.path)
            let panel = PathDetailPanel(store: store, state: state, path: item.path, dismiss: {}, retry: {})
            let (host, window) = AppLibraryFixture.mount(panel, size: PathDetailLayout.standard.size, appearance: NSAppearance(named: appearance))
            defer { window.contentView = nil }
            let labels = ["Contains protected items", "Removing this folder", "Show in Finder", "Browse folder", "Remove from cleanup", "Review 1 selected"]
            let positions = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels.dropLast() {
                XCTAssertTrue(host.bounds.contains(try XCTUnwrap(positions[label], label)))
            }
            XCTAssertNil(positions["Review 1 selected"])
            XCTAssertEqual(host.fittingSize, PathDetailLayout.standard.size)
        }
    }

    func testOnlineOnlyDetailsShowLocationAndKeepOfflineActionsOutOfReach() throws {
        let payload = #"{"path":"/SampleDisk/Cloud/Arşiv 東京","name":"Arşiv 東京","kind":"dir","alloc":7340032,"bytes":0,"files":7,"modified":1794613234,"onlineOnly":true}"#
        let item = try JSONDecoder().decode(FileItem.self, from: Data(payload.utf8))
        XCTAssertEqual(item.cleanupProtection, .onlineOnly)
        let pasteboard = NSPasteboard.withUniqueName()
        defer { pasteboard.releaseGlobally() }
        PathDetailLocation(path: item.path).copy(to: pasteboard)
        XCTAssertEqual(pasteboard.string(forType: .string), item.path)
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            let state = PathDetailState()
            state.showRecorded(item)
            let panel = PathDetailPanel(store: EbbStore(), state: state, path: item.path, dismiss: {}, retry: {}, recordedOnly: true)
            let (host, window) = AppLibraryFixture.mount(panel, size: CGSize(width: 560, height: 408), appearance: NSAppearance(named: appearance))
            defer { window.contentView = nil }
            let shown = ["Online only", "Local size unavailable", "Copy location"]
            let hidden = ["on disk", "Show in Finder", "Browse folder", "Add to cleanup"]
            let positions = try RenderedViewText.frames(in: host, labels: shown + hidden)
            for label in shown {
                XCTAssertTrue(host.bounds.contains(try XCTUnwrap(positions[label], label)))
            }
            for label in hidden { XCTAssertNil(positions[label], label) }
        }
    }

    func testRootFolderShowsItsNameInTheHeaderAndKeepsTheExactPathInLocation() throws {
        let path = "/private/tmp/Studio Archive"
        let physicalPath = "/System/Volumes/Data" + path
        let item = FileItem(path: path, name: physicalPath, kind: "dir", alloc: 4096, bytes: 4096, files: 2, modified: 0)
        let state = PathDetailState()
        state.phase = .loaded(PathExplanation(item: item))
        let panel = PathDetailPanel(store: EbbStore(), state: state, path: path, dismiss: {}, retry: {})
        let (host, window) = AppLibraryFixture.mount(panel, size: PathDetailLayout.standard.size)
        defer { window.contentView = nil }
        let headerY = host.isFlipped ? host.bounds.minY : host.bounds.maxY - 94
        let header = CGRect(x: host.bounds.minX, y: headerY, width: host.bounds.width, height: 94)
        let title = try RenderedViewText.frames(in: host, labels: ["Studio Archive"], region: header, exact: true)
        XCTAssertNotNil(title["Studio Archive"])
        let location = try RenderedViewText.frames(in: host, labels: [path], exact: true)
        XCTAssertNotNil(location[path])
    }

    private func pixels(in host: NSView, rect: CGRect) throws -> Data {
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        return try RenderedViewPixels.bytes(in: bitmap, pointSize: host.bounds.size, topRect: rect)
    }

}

private extension PathDetailLayout {
    var size: CGSize { CGSize(width: self == .file ? 660 : 740, height: self == .file ? 408 : 560) }
}
