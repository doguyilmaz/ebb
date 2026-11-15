import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class PreferencesLayoutTests: XCTestCase {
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
                    case .general: labels = ["Make it yours", "Space reminders", "Menu bar access", "GB available", "Save preferences"]
                    case .scanning: labels = ["Start here", "What stands out", "Scan behavior", "Old files", "Large files", "Parallel workers", "Keep scans fresh", "Save preferences"]
                    case .protection: labels = ["Folders to keep", "Documents", "Pictures", "Save preferences"]
                    case .connections: labels = ["Background service", "Save preferences"]
                    }
                    let frames = try RenderedViewText.frames(in: host, labels: labels)
                    for label in labels { XCTAssertNotNil(frames[label], "Visible readable label: \(page) / \(appearance) / \(size.width) / \(label)") }
                    if page == .general || page == .scanning {
                        let pair = page == .general ? ["Make it yours", "Space reminders"] : ["What stands out", "Scan behavior"]
                        let headings = try pair.map { try XCTUnwrap(frames[$0]) }
                        let edges = try PreferencePanelPixels.edges(in: host, headings: headings)
                        XCTAssertEqual(edges[0].lowerBound, edges[1].lowerBound, accuracy: 1, "Panel tops must align independently of glyph ascenders")
                        XCTAssertEqual(edges[0].upperBound, edges[1].upperBound, accuracy: 1, "The actual rendered panel bottom edges must align")
                        print("PREFERENCES_PAIR \(page) \(appearance) width=\(size.width) edges=\(edges)")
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
