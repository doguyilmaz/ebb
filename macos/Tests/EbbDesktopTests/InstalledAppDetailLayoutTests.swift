import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class InstalledAppDetailLayoutTests: XCTestCase {
    func testAppDetailsAtWorkspaceSizesAndAnAdditionalNarrowStressSize() throws {
        let bundle = "/Applications/Archive Studio.app"
        let shared = "/Users/sample/Library/Group Containers/group.example.studio"
        let targets = (1...16).map { Target(path: "/Users/sample/Library/Caches/com.example.studio/cache-\($0)", bytes: UInt64($0) * 1_048_576, alloc: UInt64($0) * 1_048_576) } + [Target(path: shared, bytes: 2_097_152, alloc: 2_097_152)]
        let variants: [(String, String, Bool, Bool, Bool)] = [
            ("normal", "Archive Studio", false, false, false),
            ("wide", "Archive Studio", false, false, false),
            ("stress", "Archive Studio", false, false, false),
            ("long", String(repeating: "Müşteri arşivi — 東京 ", count: 12), false, false, false),
            ("running", "Archive Studio", false, false, true),
            ("legacy", "Archive Studio", false, true, false),
            ("protected", "Archive Studio", true, false, false)
        ]
        for (fixture, name, protected, legacy, running) in variants {
            for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
                let store = EbbStore()
                store.supportsAppRemovalSelection = !legacy
                let app = InstalledApp(name: name, bundleId: "com.example.studio", version: "2.4.1", path: bundle, bytes: 734_003_200, alloc: 734_003_200, apple: protected, rootOwned: false, executable: "Studio", leftovers: targets, leftoverBytes: targets.reduce(0) { $0 + $1.bytes }, sharedPaths: [shared])
                let activity = AppActivity(runningPaths: running ? [bundle] : [])
                let width: CGFloat = fixture == "wide" ? 961 : fixture == "stress" ? 610 : 781
                let height: CGFloat = fixture == "wide" ? 760 : fixture == "stress" ? 540 : 600
                let host = NSHostingView(rootView: InstalledAppDetail(store: store, activity: activity, app: app).frame(width: width, height: height).environment(\.colorScheme, scheme).background(EbbTheme.paper))
                host.frame = NSRect(x: 0, y: 0, width: width, height: height)
                let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua)
                window.contentView = host
                defer { window.contentView = nil }
                window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                let table = try XCTUnwrap(outline(in: host))
                let nodes = (0..<table.numberOfRows).compactMap { table.item(atRow: $0) as? AppFileNode }
                var paths = Set(nodes.compactMap(\.path))
                for node in nodes { paths.formUnion(node.children.compactMap(\.path)) }
                XCTAssertEqual(paths, Set([bundle] + targets.map(\.path)), "Collapsed groups must still retain every file location")
                XCTAssertGreaterThan(table.visibleRect.height, 58, "At least one file row must remain usable")
                if fixture == "stress" {
                    XCTAssertGreaterThanOrEqual(table.numberOfRows, 4)
                    XCTAssertLessThanOrEqual(table.rect(ofRow: 3).maxY, table.visibleRect.maxY,
                        "Four complete file rows must fit in a 610 × 540-point inspector")
                    let labels = ["From your disk scan", "Shared data stays on your Mac", "Show in Finder", "Review reset", "16 unchecked", "1 protected"]
                    let frames = try RenderedViewText.frames(in: host, labels: labels)
                    for label in labels { XCTAssertNotNil(frames[label], label) }
                    let footerHeight = AppWorkspaceMetrics.footerHeight
                    let footer = CGRect(x: width / 2, y: host.isFlipped ? height - footerHeight : 0,
                                        width: width / 2, height: footerHeight)
                    let review = try RenderedViewText.frames(in: host, labels: ["Review removal"], region: footer)
                    XCTAssertNotNil(review["Review removal"], "Review removal must be painted in the trailing footer")
                }
                if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                    let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                    host.cacheDisplay(in: host.bounds, to: rep)
                    let data = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
                    try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
                    try data.write(to: URL(fileURLWithPath: directory).appendingPathComponent("app-detail-\(fixture)-\(appearance).png"))
                }
                print("APP_DETAIL_LAYOUT \(fixture) \(appearance) pane=\(Int(width))x\(Int(height)) list=\(Int(table.visibleRect.height))")
            }
        }
    }

    func testDataOnlyEmptyFootersAndConnectionHelpRemainReadable() throws {
        let app = InstalledApp(name: "Archive Studio", bundleId: "com.example.studio", path: "/Applications/Archive Studio.app", bytes: 734_003_200, alloc: 734_003_200, apple: false, rootOwned: false, executable: "Studio")
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            for (name, selection) in [("data-only", Set(["/Users/sample/Library/Caches/com.example.studio"])), ("empty", Set<String>())] {
                let view = InstalledAppRemovalFooter(app: app, selected: selection, inventory: AppFileInventory(app: app), bytes: selection.isEmpty ? 0 : 142_606_336, running: false, working: false, supportsRemoval: true, canReconnect: true, engineVersion: "0.8.15", review: {}, quit: {}, reconnect: {})
                let host = NSHostingView(rootView: view.frame(width: 610).environment(\.colorScheme, scheme).background(EbbTheme.paper))
                XCTAssertEqual(host.fittingSize.height, 88, accuracy: 1)
                try render(host, name: "app-footer-\(name)-\(appearance)", appearance: appearance)
            }
            let host = NSHostingView(rootView: AppRemovalConnectionHelp(version: "0.1.6").environment(\.colorScheme, scheme).background(EbbTheme.paper))
            XCTAssertEqual(host.fittingSize.width, 360, accuracy: 1)
            XCTAssertLessThan(host.fittingSize.height, 260)
            try render(host, name: "app-connection-help-\(appearance)", appearance: appearance)
        }
    }

    func testFullyKeptFilesExplainWhyThereIsNoRemovalEvenWhenTheAppIsRunning() throws {
        let app = InstalledApp(name: "Studio", bundleId: "com.example.studio", path: "/Applications/Studio.app",
            bytes: 1024, alloc: 1024, apple: false, rootOwned: true, executable: "Studio")
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            let footer = InstalledAppRemovalFooter(app: app, selected: [], inventory: AppFileInventory(app: app), bytes: 0,
                running: true, working: false, supportsRemoval: true, canReconnect: false, engineVersion: "0.8.636",
                review: {}, quit: {}, reconnect: {})
            let (host, window) = AppLibraryFixture.mount(footer, size: CGSize(width: 610, height: AppWorkspaceMetrics.footerHeight),
                appearance: NSAppearance(named: appearance))
            defer { window.contentView = nil }
            let labels = ["This app and its files stay on your Mac", "Review removal", "Quit app"]
            let frames = try RenderedViewText.frames(in: host, labels: labels)
            let message = try XCTUnwrap(frames[labels[0]])
            XCTAssertTrue(host.bounds.contains(message))
            XCTAssertFalse(message.intersects(try XCTUnwrap(frames[labels[1]])))
            XCTAssertNil(frames[labels[2]])
        }
    }

    func testSelectionLinksAndKeptEvidenceFitTheNarrowDecisionBar() throws {
        for appearance in [NSAppearance.Name.aqua, .darkAqua] {
            for link in ["Show 29 hidden", "Back to filter"] {
                let view = AppRemovalDecisionBar(title: "Quit this app before reviewing removal", blocked: true,
                    includesApp: false, selectedCount: 32, bytes: 4_290_967_296,
                    selectionLink: link, previous: true, reviewEnabled: false, review: {}) {
                        Button("Quit app") {}.controlSize(.large)
                    } evidence: {
                        Text("14 kept · Check notes").font(EbbTheme.caption)
                    }
                let (host, window) = AppLibraryFixture.mount(view.buttonStyle(EbbButtonStyle()),
                    size: CGSize(width: 610, height: AppWorkspaceMetrics.footerHeight), appearance: NSAppearance(named: appearance))
                defer { window.contentView = nil }
                let labels = [link, "32 selected", "Previous selection", "14 kept", "Quit app", "Review data"]
                let frames = try RenderedViewText.frames(in: host, labels: labels)
                for label in labels { XCTAssertTrue(host.bounds.contains(try XCTUnwrap(frames[label], label)), label) }
                let selectionLink = try XCTUnwrap(frames[link])
                XCTAssertFalse(selectionLink.intersects(try XCTUnwrap(frames["Quit app"])))
                XCTAssertFalse(selectionLink.intersects(try XCTUnwrap(frames["Review data"])))
            }
        }
    }

    private func render(_ host: NSView, name: String, appearance: String) throws {
        host.frame = NSRect(origin: .zero, size: host.fittingSize)
        let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua)
        window.contentView = host
        defer { window.contentView = nil }
        window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
        if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
            let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: rep)
            let data = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
            try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
            try data.write(to: URL(fileURLWithPath: directory).appendingPathComponent(name + ".png"))
        }
    }

    func testMinimumWorkspaceContentProfileUsesTheActualAppDetailWidth() throws {
        let store = EbbStore()
        store.supportsAppRemovalSelection = true
        store.apps = [InstalledApp(name: "Archive Studio", bundleId: "com.example.studio", version: "2.4.1", path: "/Applications/Archive Studio.app", bytes: 734_003_200, alloc: 734_003_200, apple: false, rootOwned: false, executable: "Studio", leftovers: (1...16).map { Target(path: "/Users/sample/Library/Caches/com.example.studio/cache-\($0)", bytes: 1_048_576, alloc: 1_048_576) }, leftoverBytes: 16_777_216)]
        // WindowGroup: 1200×740; navigation rail: 88; workspace status: 36.
        let host = NSHostingView(rootView: InstalledAppsView(store: store).frame(width: 1112, height: 704)
            .font(EbbTheme.body).foregroundStyle(EbbTheme.ink).buttonStyle(EbbButtonStyle()).background(EbbTheme.paper))
        host.frame = NSRect(x: 0, y: 0, width: 1112, height: 704)
        let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        defer { window.contentView = nil }
        window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
        let table = try XCTUnwrap(outline(in: host))
        let scroll = try XCTUnwrap(table.enclosingScrollView)
        XCTAssertEqual(scroll.bounds.width, 781 - 2 * StorageWorkspaceLayout.inset, accuracy: 1)
        XCTAssertGreaterThan(table.visibleRect.height, 174)
        let library = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSTableView }.first { !($0 is NSOutlineView) })
        let libraryScroll = try XCTUnwrap(library.enclosingScrollView)
        XCTAssertEqual(libraryScroll.convert(libraryScroll.bounds, to: host).maxY,
            scroll.convert(scroll.bounds, to: host).maxY, accuracy: 1,
            "Library and file review must end at the same footer boundary")
        let labels = try RenderedViewText.frames(in: host, labels: ["Choose app", "Review removal"])
        let choose = try XCTUnwrap(labels["Choose app"]), review = try XCTUnwrap(labels["Review removal"])
        XCTAssertEqual(choose.midY, review.midY, accuracy: 2, "Footer actions should share a visual baseline")
        print("APP_WORKSPACE_MINIMUM detailWidth=\(Int(scroll.bounds.width)) listHeight=\(Int(table.visibleRect.height))")
        if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
            let rep = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: rep)
            let data = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
            try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
            try data.write(to: URL(fileURLWithPath: directory).appendingPathComponent("app-workspace-minimum.png"))
        }
    }

    private func outline(in view: NSView) -> NSOutlineView? {
        if let table = view as? NSOutlineView { return table }
        return view.subviews.lazy.compactMap { self.outline(in: $0) }.first
    }
}
