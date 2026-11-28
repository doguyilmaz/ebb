import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class PreferencesLayoutTests: XCTestCase {
    func testProtectionDistinguishesAnEmptySavedListFromRulesStillToLoad() throws {
        for loaded in [false, true] {
            let store = EbbStore()
            if loaded {
                let settings = Settings(root: "", threads: 0, staleDays: 90, largeFile: "1GB", protect: [], backgroundScans: true, lowSpaceGb: 20)
                store.settings = settings
                store.preferencesState.accept(settings)
            }
            let (host, window) = AppLibraryFixture.mount(PreferencesView(store: store, initialPage: .protection),
                size: CGSize(width: 720, height: 740), appearance: NSAppearance(named: .aqua))
            defer { window.contentView = nil }
            let frames = try RenderedViewText.frames(in: host, labels: ["No folder rules", "loaded"])
            XCTAssertEqual(frames["No folder rules"] != nil, loaded)
            XCTAssertEqual(frames["loaded"] != nil, !loaded)
        }
    }

    func testProtectionDraftShowsRecentAdditionAndSavedRemovalAboveTheLongList() throws {
        let saved = ["~/Legacy Archive/**"] + (1...12).map { "~/Keep \($0)/**" }
        for (appearance, scheme) in [(NSAppearance.Name.aqua, ColorScheme.light), (.darkAqua, .dark)] {
            let store = EbbStore()
            let settings = Settings(root: "", threads: 0, staleDays: 90, largeFile: "1GB", protect: saved, backgroundScans: true, lowSpaceGb: 20)
            store.settings = settings
            store.preferencesState.accept(settings)
            store.preferencesState.removeProtection(saved[0])
            store.preferencesState.addProtection("~/Screenshots/**")
            let panel = PreferencesView(store: store, initialPage: .protection).environment(\.colorScheme, scheme)
            let (host, window) = AppLibraryFixture.mount(panel, size: CGSize(width: 720, height: 740), appearance: NSAppearance(named: appearance))
            defer { window.contentView = nil }

            let scrolls = AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }
            XCTAssertEqual(scrolls.count, 1, "Protection has one rules scroller")
            let scroll = try XCTUnwrap(scrolls.first)
            XCTAssertGreaterThan(scroll.contentSize.height, 244, "Narrow Settings still shows at least four rule rows")
            let labels = ["Add a folder", "Edit patterns", "Screenshots", "Pending addition", "Legacy Archive", "Pending removal", "Common folders", "Review changes"]
            let frames = try RenderedViewText.frames(in: host, labels: labels)
            for label in labels { XCTAssertTrue(host.bounds.contains(try XCTUnwrap(frames[label], label)), label) }
            let addition = try XCTUnwrap(frames["Pending addition"])
            let removal = try XCTUnwrap(frames["Pending removal"])
            XCTAssertEqual(addition.midY, try XCTUnwrap(frames["Screenshots"]).midY, accuracy: 18)
            XCTAssertEqual(removal.midY, try XCTUnwrap(frames["Legacy Archive"]).midY, accuracy: 18)
            XCTAssertEqual(abs(addition.midY - removal.midY), 61, accuracy: 3)
        }
    }

    func testSettingsPagesFitBothWindowSizesAndKeepTheirControlsReadable() async throws {
        let suite = "ebb.preferences-layout.\(UUID())", preferences = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        for size in [CGSize(width: 1112, height: 704), CGSize(width: 720, height: 740)] {
            for (appearance, scheme) in [("light", ColorScheme.light), ("dark", .dark)] {
                for page in PreferencesPage.allCases {
                    let store = EbbStore()
                    store.settings = Settings(root: "/owned/Müşteri arşivi/東京/Creative work", threads: 0, staleDays: 90, largeFile: "1GB", protect: ["~/Documents/**", "~/Pictures/**"], backgroundScans: true, lowSpaceGb: 20)
                    store.preferencesState.accept(try XCTUnwrap(store.settings))
                    let loaded = expectation(description: "Fixture service status is read")
                    var service = ServiceReviewFixture.service("running")
                    service = ServiceSettingsService(status: { loaded.fulfill(); return ServiceReviewFixture.daemon("running") }, latest: service.latest, read: service.read, pid: service.pid, review: service.review, start: service.start, wait: service.wait, now: service.now)
                    let panel = PreferencesView(store: store, initialPage: page, service: service).defaultAppStorage(preferences).environment(\.colorScheme, scheme)
                    let (host, window) = AppLibraryFixture.mount(panel, size: size)
                    window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua)
                    defer { window.contentView = nil }
                    if page == .connections { await fulfillment(of: [loaded], timeout: 2) } else { loaded.isInverted = true; await fulfillment(of: [loaded], timeout: 0.01) }
                    window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                    let scroll = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? NSScrollView }.first)
                    let document = try XCTUnwrap(scroll.documentView)
                    XCTAssertLessThanOrEqual(document.bounds.height, scroll.contentSize.height + 1, "Default \(page) at \(size) should fit without an outer scrollbar")
                    let labels: [String]
                    switch page {
                    case .general: labels = ["Appearance", "Applies immediately", "Space reminders", "Menu bar access", "GB available", "Save preferences"]
                    case .scanning: labels = ["Default location", "What stands out", "Scan behavior", "Old files", "Large files", "Parallel workers", "Keep scans fresh", "Save preferences"]
                    case .protection: labels = ["Folders to keep", "Documents", "Pictures", "Save to apply folder rules", "Save preferences"]
                    case .connections: labels = ["Background service", "Save preferences"]
                    }
                    let frames = try RenderedViewText.frames(in: host, labels: labels)
                    for label in labels { XCTAssertNotNil(frames[label], "Visible readable label: \(page) / \(appearance) / \(size.width) / \(label)") }
                    if page == .general || page == .scanning {
                        let pair = page == .general ? ["Appearance", "Space reminders"] : ["What stands out", "Scan behavior"]
                        let headerBand = CGRect(x: 0, y: page == .general ? 120 : 260, width: size.width, height: 98)
                        let visibleHeadings = try RenderedViewText.frames(in: host, labels: pair, region: headerBand)
                        let headings = try pair.map { try XCTUnwrap(visibleHeadings[$0], "One-line section heading: \($0)") }
                        let edges = try PreferencePanelPixels.edges(in: host, headings: headings)
                        XCTAssertEqual(edges[0].minY, edges[1].minY, accuracy: 1, "Panel tops must align independently of glyph ascenders")
                        XCTAssertEqual(edges[0].maxY, edges[1].maxY, accuracy: 1, "The actual rendered panel bottom edges must align")
                        XCTAssertEqual(edges[0].width, edges[1].width, accuracy: 2, "The paired panels must have the same width")
                        print("PREFERENCES_PAIR \(page) \(appearance) width=\(size.width) edges=\(edges)")
                    }
                    if page == .scanning {
                        XCTAssertEqual(try XCTUnwrap(frames["Old files"]).midY, try XCTUnwrap(frames["Parallel workers"]).midY, accuracy: 2)
                        XCTAssertEqual(try XCTUnwrap(frames["Large files"]).midY, try XCTUnwrap(frames["Keep scans fresh"]).midY, accuracy: 2)
                    }
                    print("PREFERENCES_LAYOUT \(page) \(appearance) width=\(size.width) viewport=\(scroll.contentSize.height) document=\(document.bounds.height)")
                    if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
                        try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("preferences-\(page)-\(Int(size.width))-\(appearance).png"))
                    }
                    await store.stop()
                }
            }
        }
    }
}
