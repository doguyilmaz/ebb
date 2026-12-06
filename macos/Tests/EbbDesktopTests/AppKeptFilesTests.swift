import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class AppKeptFilesTests: XCTestCase {
    private let app = ApplicationMetadata(name: "Archive Studio", bundleId: "org.example.archive", path: "/Applications/Archive Studio.app")

    func testSameNamedKeptFilesShowDifferentParentLocations() {
        let cell = AppKeptFileCell()
        for parent in ["Application Scripts", "Group Containers"] {
            let path = "/Users/sample/Library/\(parent)/group.org.example.studio"
            cell.configure(.init(path: path, relation: "entitlement", shared: true, role: "data", state: "kept"))
            let text = cell.subviews.compactMap { ($0 as? NSTextField)?.stringValue }
            XCTAssertEqual(text, ["group.org.example.studio", "Library/\(parent)"])
            XCTAssertEqual(cell.toolTip, path)
        }
    }

    func testMatchingAppIsSearchableAndStaysInReadOnlyEvidence() throws {
        let match = ApplicationRelatedMatch(name: "Archive Studio 東京", path: "/Applications/Old Versions/Archive Studio.app",
            bundleId: "org.example.archive", kind: "same-identifier")
        let shared = ApplicationInspectionLocation(path: "/Owned/Library/Preferences/org.example.archive.plist",
            relation: "identifier", shared: true, keptBecause: "Another installed app also matches this location.",
            role: "data", state: "kept", otherApplication: match)
        let report = ApplicationInspectionReport(application: app, locations: [shared], complete: true)
        let decoded = try JSONDecoder().decode(ApplicationInspectionReport.self, from: JSONEncoder().encode(report))
        let labels = ["Matching app", "Same bundle identifier", "Old Versions", "Copy app path"]
        for query in ["東京", "Old Versions", "org.example.archive"] {
            let shown = AppKeptFilesPresentation(report: decoded, query: query)
            XCTAssertEqual(shown.visible, [shared])
            let node = shown.node(for: shared)
            XCTAssertEqual(node.evidence.otherApplication, match)
            XCTAssertTrue(node.removablePaths.isEmpty)
        }
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            let node = AppKeptFilesPresentation(report: decoded, query: "").node(for: shared)
            let view = AppFileEvidenceView(node: node, embedded: true, showsLocationCopyAction: false).background(EbbTheme.paper)
            let (host, window) = AppLibraryFixture.mount(view, size: CGSize(width: 400, height: 370),
                appearance: NSAppearance(named: appearance))
            defer { window.contentView = nil }
            let frames = try RenderedViewText.frames(in: host, labels: labels + ["Copy location"])
            XCTAssertNil(frames["Copy location"], "The inspector already owns the selected file's copy action")
            for label in labels {
                XCTAssertTrue(host.bounds.contains(try XCTUnwrap(frames[label], label)))
            }
            XCTAssertLessThan(try XCTUnwrap(frames["Matching app"]).maxY, host.bounds.height)
        }
    }

    func testVisitingNotesKeepsTheNativeListSelectionAndViewport() throws {
        let locations = (0..<40).map { ApplicationInspectionLocation(path: "/Users/sample/Library/Group Containers/group.org.example.\($0)", relation: "entitlement", shared: true, role: "data", state: "kept") }
        let report = ApplicationInspectionReport(application: app, locations: locations, complete: false, issues: [.init(path: "/Users/sample/Library", message: "Partial check")])
        let host = NSHostingView(rootView: AppInspectionKeptFiles(report: report))
        host.frame.size = host.fittingSize
        let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false); window.contentView = host
        defer { window.contentView = nil }; host.layoutSubtreeIfNeeded()
        let table = try XCTUnwrap(SourcesFixture.views(host).compactMap { $0 as? NativeFileTableView }.first)
        let scroll = try XCTUnwrap(table.enclosingScrollView)
        let picker = try XCTUnwrap(SourcesFixture.views(host).compactMap { $0 as? NSSegmentedControl }.first)
        let action = try XCTUnwrap(picker.action)
        table.selectRowIndexes(IndexSet(integer: 20), byExtendingSelection: false)
        host.layoutSubtreeIfNeeded(); table.scroll(NSPoint(x: 0, y: 1000))
        let position = scroll.contentView.bounds.minY, frame = scroll.convert(scroll.bounds, to: host)
        for _ in 0..<3 {
            picker.selectedSegment = 1; XCTAssertTrue(NSApp.sendAction(action, to: picker.target, from: picker)); host.layoutSubtreeIfNeeded()
            XCTAssertFalse(table.isEnabled)
            picker.selectedSegment = 0; XCTAssertTrue(NSApp.sendAction(action, to: picker.target, from: picker)); host.layoutSubtreeIfNeeded()
            XCTAssertTrue(SourcesFixture.views(host).contains { $0 === table })
            XCTAssertTrue(table.isEnabled); XCTAssertEqual(table.selectedRow, 20)
            XCTAssertEqual(scroll.contentView.bounds.minY, position, accuracy: 1)
            XCTAssertEqual(scroll.convert(scroll.bounds, to: host), frame)
        }
    }

    func testNativeListSupportsKeyboardAndRetiresItsBinding() throws {
        let locations = (0..<40).map { ApplicationInspectionLocation(path: "/Users/sample/Library/Caches/org.example.archive-\($0)", role: "data", state: "kept", reason: "Shared location") }
        let coordinator = AppKeptFilesListCoordinator()
        let scroll = AppKeptFilesList.makeScroll(coordinator: coordinator)
        scroll.frame = CGRect(x: 0, y: 0, width: 270, height: 280)
        let window = NSWindow(contentRect: scroll.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = scroll; defer { window.contentView = nil }
        let table = try XCTUnwrap(coordinator.table)
        var observed: [String] = []
        coordinator.select = { observed.append($0) }
        coordinator.update(locations, selectedPath: nil, enabled: true); scroll.layoutSubtreeIfNeeded()
        XCTAssertEqual(table.numberOfRows, 40); XCTAssertEqual(table.selectedRow, 0); XCTAssertTrue(observed.isEmpty)
        let down = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: "\u{F701}", charactersIgnoringModifiers: "\u{F701}", isARepeat: false, keyCode: 125))
        table.keyDown(with: down)
        XCTAssertEqual(table.selectedRow, 1); XCTAssertEqual(observed, [locations[1].path])
        table.scroll(NSPoint(x: 0, y: 600)); let position = scroll.contentView.bounds.minY
        coordinator.update(locations, selectedPath: locations[1].path, enabled: true); scroll.layoutSubtreeIfNeeded()
        XCTAssertEqual(scroll.contentView.bounds.minY, position, accuracy: 1)
        XCTAssertEqual(observed.count, 1, "Rendering the selected detail must not replay a user selection")
        coordinator.update(Array(locations.suffix(2)), selectedPath: locations[1].path, enabled: false)
        XCTAssertEqual(table.selectedRow, 0); XCTAssertEqual(observed.count, 1)
        table.selectRowIndexes(IndexSet(integer: 1), byExtendingSelection: false)
        XCTAssertEqual(observed.count, 1)
        var owner: NSObject? = NSObject(); weak var released = owner
        coordinator.select = { [owner = owner!] _ in _ = owner }
        owner = nil; XCTAssertNotNil(released)
        coordinator.detach()
        XCTAssertNil(released); XCTAssertNil(table.delegate); XCTAssertNil(table.dataSource); XCTAssertFalse(table.isEnabled)
        coordinator.update(locations, selectedPath: nil, enabled: true)
        XCTAssertFalse(table.isEnabled)
    }

    func testSearchExplainsKeptLocationsWithoutMakingThemRemovable() throws {
        let shared = ApplicationInspectionLocation(path: "/Users/sample/Library/Group Containers/group.org.example.archive", relation: "entitlement", shared: true, keptBecause: "Other apps may share these files.", role: "data", state: "measured", bytes: 100, alloc: 100)
        let uncertain = ApplicationInspectionLocation(path: "/Users/sample/Library/LaunchAgents/org.example.old.plist", relation: "identifier", uncertain: true, role: "data", state: "kept", reason: "Historical relationship; ownership is not established.")
        let selectable = ApplicationInspectionLocation(path: app.path, role: "application", state: "measured", bytes: 1000, alloc: 1000)
        let report = ApplicationInspectionReport(application: app, locations: [shared, selectable, uncertain], complete: false)
        let all = AppKeptFilesPresentation(report: report, query: "  ")
        XCTAssertEqual(all.kept, [shared, uncertain]); XCTAssertEqual(all.visible, all.kept)
        XCTAssertEqual(all.selected(uncertain.path), uncertain)
        XCTAssertEqual(all.selected("/retired/path"), shared)
        for query in ["GROUP CONTAINERS", "declared app group", "other apps"] {
            let filtered = AppKeptFilesPresentation(report: report, query: query)
            XCTAssertEqual(filtered.visible, [shared]); XCTAssertEqual(filtered.selected(uncertain.path), shared)
        }
        XCTAssertEqual(AppKeptFilesPresentation(report: report, query: "historical").visible, [uncertain])
        XCTAssertTrue(AppKeptFilesPresentation(report: report, query: "/Applications/").visible.isEmpty)
        XCTAssertNil(AppKeptFilesPresentation(report: report, query: "unmatched").selected(shared.path))
        for location in all.visible {
            let node = all.node(for: location)
            XCTAssertTrue(node.removablePaths.isEmpty)
            XCTAssertEqual(node.path, location.path)
            XCTAssertFalse(node.evidence.explanation.isEmpty)
            XCTAssertEqual(node.keptReason, location.reason ?? location.keptBecause)
        }
        XCTAssertEqual(report.locations, [shared, selectable, uncertain])
    }

    func testKeptFilesAndNotesRemainBoundedWithLongReasonsAndManyLocations() throws {
        let path = "/Users/sample/Library/Group Containers/group.org.example.research-archive"
        let locations = (0..<200).map { index in ApplicationInspectionLocation(path: path + "-\(index)", relation: "entitlement", shared: true, keptBecause: index == 0 ? String(repeating: "Other applications and extensions may share this group. ", count: 18) : "Used by other apps.", role: "data", state: "kept") }
        let issue = ApplicationCatalogueIssue(path: "/Users/sample/Library/Application Support/Research archive", message: "Some locations could not be checked. Your files stay kept.")
        for (name, report, current) in [
            ("regular", ApplicationInspectionReport(application: app, locations: Array(locations.dropFirst().prefix(8)), complete: false, issues: [issue]), true),
            ("many", ApplicationInspectionReport(application: app, locations: locations, complete: false, issues: [issue]), true),
            ("earlier", ApplicationInspectionReport(application: app, locations: locations, complete: false), false),
            ("notes", ApplicationInspectionReport(application: app, locations: [], complete: false, issues: [issue]), true),
            ("empty", ApplicationInspectionReport(application: app, locations: [], complete: true), true)
        ] {
            for dark in [false, true] {
                let host = NSHostingView(rootView: AppInspectionKeptFiles(report: report, isCurrent: current).environment(\.colorScheme, dark ? .dark : .light))
                host.frame.size = host.fittingSize
                let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua); window.contentView = host
                defer { window.contentView = nil }; host.layoutSubtreeIfNeeded()
                XCTAssertEqual(host.bounds.size, CGSize(width: 704, height: 470))
                let scrolls = SourcesFixture.views(host).compactMap { $0 as? NSScrollView }
                for scroll in scrolls {
                    XCTAssertTrue(host.bounds.contains(scroll.convert(scroll.bounds, to: host)), name)
                    XCTAssertEqual(scroll.scrollerStyle, .overlay)
                    XCTAssertEqual(scroll.verticalScroller?.controlSize, .small)
                }
                let labels = name == "notes" ? ["Notes", "Research archive"] : name == "earlier" ? ["Earlier check"] : ["Kept on your Mac"]
                // Check actual painting as well as SwiftUI's proposed dimensions.
                let rendered = try RenderedViewText.frames(in: host, labels: labels)
                for label in labels { XCTAssertNotNil(rendered[label], name + " · " + label) }
                if let directory = ProcessInfo.processInfo.environment["EBB_KEPT_FILES_RENDER_DIR"] {
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("\(name)-\(dark ? "dark" : "light").png"))
                }
            }
        }
    }
}
