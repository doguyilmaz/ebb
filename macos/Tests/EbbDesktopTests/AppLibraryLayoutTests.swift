import AppKit
import EbbCore
import SwiftUI
import Testing
@testable import EbbDesktop

@MainActor
struct AppLibraryLayoutTests {
    @Test func savedSearchWithNoMatchOffersToClearTheSearch() throws {
        let suite = "ebb.app-library-empty-search." + UUID().uuidString
        let preferences = try #require(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        preferences.set("/Volumes/Absent/", forKey: "apps.filter")
        let state = InstalledAppsState(preferences: preferences)
        let store = EbbStore(appsState: state)
        store.apps = [AppLibraryFixture.app(0)]
        let (host, window) = AppLibraryFixture.mount(InstalledAppsView(store: store, activity: AppActivity(runningPaths: [])))
        defer { window.contentView = nil }
        let labels = try RenderedViewText.frames(in: host, labels: ["No matching apps", "Clear search", "Scan this Mac"])
        #expect(labels["No matching apps"] != nil && labels["Clear search"] != nil)
        #expect(labels["Scan this Mac"] == nil)
        state.filter = ""
        #expect(state.selectedPath == store.apps.first?.path)
    }

    @Test func recoveryForAMissingReviewDoesNotOpenTheFirstSameNamedApp() throws {
        let suite = "ebb.app-review-destination.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let state = InstalledAppsState(preferences: defaults)
        let store = EbbStore(appsState: state)
        let neighbor = AppLibraryFixture.app(2, name: "Harbor Studio")
        let path = "/Volumes/Archive/Applications/Harbor Studio.app"
        store.apps = [neighbor]
        store.showApplicationFromReview(.init(name: neighbor.name, path: path, applicationMissing: false, complete: true))
        let (host, window) = AppLibraryFixture.mount(InstalledAppsView(store: store, activity: AppActivity(runningPaths: [])))
        defer { window.contentView = nil }
        host.layoutSubtreeIfNeeded()

        let frames = try RenderedViewText.frames(in: host, labels: ["Reviewed installation unavailable", path, "Review removal…"])
        #expect(frames["Reviewed installation unavailable"] != nil)
        #expect(frames[path] != nil)
        #expect(frames["Review removal…"] == nil)
        #expect(state.selectedPath == nil)
    }

    @Test func nativeLibraryStatesRemainReadableAtTheWorkspaceMinimum() throws {
        let suite = "ebb.app-library-layout.\(UUID().uuidString)"
        let preferences = try #require(UserDefaults(suiteName: suite))
        defer { preferences.removePersistentDomain(forName: suite) }
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            for variant in ["normal", "search", "no-matches", "long", "copies", "spellings", "running", "kept", "loading", "empty"] {
                let state = InstalledAppsState(preferences: preferences)
                state.filter = ""; state.sort = "name"
                let store = EbbStore(appsState: state)
                store.supportsAppRemovalSelection = true
                let names = ["Archive Studio", "Browser", "Media Studio", "Notes", "Terminal", "Video Studio", "Writer"]
                store.apps = names.enumerated().map { AppLibraryFixture.app($0.offset, name: variant == "long" && $0.offset == 0 ? "Archive Studio — Müşteri arşivi 東京 — designs, references and client deliverables" : $0.element) }
                if variant == "copies" {
                    let app = AppLibraryFixture.app(0, name: "Archive Studio")
                    let copy = InstalledApp(name: app.name, bundleId: app.bundleId, version: "2.4.1", path: "/SampleDisk/Downloads/Archive Studio.app", bytes: app.bytes, alloc: app.alloc, apple: false, rootOwned: false, executable: app.executable)
                    store.apps = [app, copy]
                }
                if variant == "spellings" {
                    store.apps = ["/Volumes/Caf\u{e9}/Studio.app", "/Volumes/Cafe\u{301}/Studio.app"].map {
                        InstalledApp(name: "Studio", bundleId: "org.fixture.studio", version: "1.0.0", path: $0,
                                     bytes: 65536, alloc: 65536, apple: false, rootOwned: false, executable: "Studio")
                    }
                }
                state.selectedPath = store.apps.first?.path
                if variant == "search" { state.filter = "Media" }
                if variant == "no-matches" { state.filter = "No matching applications" }
                if variant == "kept", let first = store.apps.first { state.rememberRemovalChoice([first.path], for: first.path) }
                if variant == "loading" { store.loading = true }
                if variant == "empty" { store.apps = [] }
                let activity = AppActivity(runningPaths: variant == "running" ? Set(store.apps.map(\.path)) : [])
                let panel = InstalledAppsView(store: store, activity: activity).font(EbbTheme.body).foregroundStyle(EbbTheme.ink).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper)
                let (host, window) = AppLibraryFixture.mount(panel)
                window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua)
                defer { window.contentView = nil }
                window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                if variant != "empty" {
                    let list = try #require(AppLibraryFixture.views(host).compactMap { $0 as? NSTableView }.first { !($0 is NSOutlineView) })
                    if variant == "spellings" {
                        let path = store.apps[1].path
                        let row = try #require(state.listing.row(for: path))
                        list.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
                        host.layoutSubtreeIfNeeded()
                        #expect(FilePathKey.matches(state.selectedPath, path))
                        let cell = try #require(list.view(atColumn: 0, row: row, makeIfNecessary: true) as? InstalledAppListCell)
                        #expect(cell.toolTip?.contains(FilePathKey(path: path).encodedSpelling) == true)
                    }
                    #expect(list.visibleRect.height >= 400)
                    #expect(list.isEnabled == (variant != "loading"))
                    let expected = variant == "search" ? 1 : variant == "no-matches" ? 0 : store.apps.count
                    #expect(list.numberOfRows == expected)
                    print("APP_LIBRARY_LAYOUT \(variant) \(appearance) width=\(list.visibleRect.width) height=\(list.visibleRect.height) rows=\(list.numberOfRows)")
                }
                if variant == "search" || variant == "no-matches" {
                    let frames = try RenderedViewText.frames(in: host, labels: ["Open app is outside results", "Clear search"])
                    #expect(frames["Open app is outside results"] != nil)
                    #expect(frames["Clear search"] != nil)
                    #expect(state.selectedPath == store.apps.first?.path)
                }
                if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                    let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                    host.cacheDisplay(in: host.bounds, to: bitmap)
                    let png = try #require(bitmap.representation(using: .png, properties: [:]))
                    try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
                    try png.write(to: URL(fileURLWithPath: directory).appendingPathComponent("app-library-\(variant)-\(appearance).png"))
                }
            }
        }
    }
}
