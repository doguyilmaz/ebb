import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class AppGridLayoutTests: XCTestCase {
    func testIconLibraryAtMinimumWorkspaceSizeInBothAppearances() throws {
        let suite = "ebb.app-grid-layout.\(UUID())", preferences = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", .dark)] {
            for variant in ["normal", "long", "copies", "running", "no-matches"] {
                let state = InstalledAppsState(preferences: preferences)
                state.layout = .icons; state.filter = ""; state.sort = "name"
                let store = EbbStore(appsState: state)
                store.supportsAppRemovalSelection = true
                let names = ["Archive Studio", "Browser", "Media Studio", "Notes", "Terminal", "Video Studio", "Writer"]
                store.apps = names.enumerated().map { AppLibraryFixture.app($0.offset, name: variant == "long" && $0.offset == 0 ? "Archive Studio — Müşteri arşivi 東京 — designs, references and client deliverables" : $0.element) }
                if variant == "copies" {
                    let app = AppLibraryFixture.app(0, name: "Archive Studio")
                    store.apps = [app, InstalledApp(name: app.name, bundleId: app.bundleId, path: "/SampleDisk/Downloads/Archive Studio.app", bytes: app.bytes, alloc: app.alloc, apple: false, rootOwned: false, executable: app.executable)]
                }
                state.selectedPath = store.apps.first?.path
                if variant == "no-matches" { state.filter = "No matching applications" }
                let activity = AppActivity(runningPaths: variant == "running" ? Set(store.apps.map(\.path)) : [])
                let panel = InstalledAppsView(store: store, activity: activity).font(EbbTheme.body()).foregroundStyle(EbbTheme.ink).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper)
                let (host, window) = AppLibraryFixture.mount(panel)
                window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua)
                defer { window.contentView = nil }
                window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                let grid = try XCTUnwrap(AppLibraryFixture.views(host).compactMap { $0 as? InstalledAppsGridView }.first)
                XCTAssertGreaterThanOrEqual(grid.visibleRect.height, 400)
                XCTAssertEqual(grid.numberOfItems(inSection: 0), variant == "no-matches" ? 0 : store.apps.count)
                if variant != "no-matches" {
                    let a = try XCTUnwrap(grid.layoutAttributesForItem(at: IndexPath(item: 0, section: 0))?.frame)
                    let b = try XCTUnwrap(grid.layoutAttributesForItem(at: IndexPath(item: 1, section: 0))?.frame)
                    XCTAssertEqual(a.minY, b.minY); XCTAssertGreaterThan(b.minX, a.maxX)
                }
                if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                    let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent("app-grid-\(variant)-\(appearance).png"))
                }
            }
        }
    }
}
