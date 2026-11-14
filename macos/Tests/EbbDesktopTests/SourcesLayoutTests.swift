import AppKit
import EbbCore
import SwiftUI
import Testing
@testable import EbbDesktop

@MainActor
struct SourcesLayoutTests {
    @Test func packagePanelsStayReadableAndStationaryAcrossStatesAndLongData() throws {
        let defaults = UserDefaults.standard, saved = UserDefaults.standard.object(forKey: "sources.packages")
        defer { if let saved { defaults.set(saved, forKey: "sources.packages") } else { defaults.removeObject(forKey: "sources.packages") } }
        for width in [1112.0, 900.0] {
            for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
                var stableListFrame: CGRect?
                for variant in ["packages", "long", "cache", "empty", "loading", "error", "independent-error", "cached-error", "refreshing", "no-matches", "flows"] {
                    defaults.set(variant != "flows", forKey: "sources.packages")
                    let store = EbbStore(); store.section = .sources
                    if variant == "loading" { store.loading = true; store.packagePhase = .loading }
                    else if variant == "error" || variant == "independent-error" { store.loading = variant == "independent-error"; store.packagePhase = .failed(String(repeating: "Metadata unavailable. ", count: 100)) }
                    else {
                        store.packages = try SourcesFixture.inventory(long: variant == "long", empty: variant == "empty"); store.sources = try SourcesFixture.graph()
                        store.sourcePhase = .ready; store.packagePhase = .ready
                    }
                    if variant == "cache" { store.packageBrowser.scope = .cache }
                    if variant == "no-matches" { store.packageBrowser.query = "No such package" }
                    if variant == "cached-error" { store.packagePhase = .failed(String(repeating: "Metadata unavailable. ", count: 100)) }
                    if variant == "refreshing" { store.packagePhase = .loading }
                    let host = NSHostingView(rootView: SourcesView(store: store).frame(width: width, height: 704).font(EbbTheme.body()).foregroundStyle(EbbTheme.ink).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper))
                    host.frame = CGRect(x: 0, y: 0, width: width, height: 704)
                    let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                    window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua); window.contentView = host
                    defer { window.contentView = nil }
                    window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                    let tables = SourcesFixture.views(host).compactMap { $0 as? NativeFileTableView }
                    if let list = tables.first(where: { $0.accessibilityLabel() == "Packages in this scan" }), let scroll = list.enclosingScrollView {
                        let frame = host.convert(scroll.bounds, from: scroll)
                        #expect(frame.width >= 330 && frame.height >= 300)
                        #expect(list.numberOfRows == store.packageBrowser.listing.count)
                        if let stableListFrame { #expect(frame == stableListFrame) } else { stableListFrame = frame }
                        #expect(scroll.scrollerStyle == .overlay && scroll.verticalScroller?.controlSize == .small)
                        if list.numberOfRows > 0, let cell = list.view(atColumn: 0, row: 0, makeIfNecessary: true) as? PackageListCell {
                            cell.layoutSubtreeIfNeeded()
                            #expect(cell.name.bounds.width >= 200 && cell.name.font?.pointSize == 15)
                            #expect(cell.size.intrinsicContentSize.width <= cell.size.bounds.width)
                            #expect(cell.name.frame.maxX < cell.size.frame.minX)
                        }
                        print("PACKAGE_LAYOUT \(variant) \(appearance) \(width) list=\(frame) rows=\(list.numberOfRows)")
                    } else if store.packages != nil && variant != "flows" { Issue.record("Expected native package list") }
                    if let locations = tables.first(where: { $0.accessibilityLabel() == "Project locations for the selected package" }), let scroll = locations.enclosingScrollView {
                        #expect(scroll.bounds.height >= 150)
                        #expect(locations.numberOfRows == store.packageBrowser.selected?.projects.count)
                    }
                    try render(host, name: "sources-\(variant)-\(appearance)-\(Int(width))")
                }
            }
        }
    }
    @Test func fullVersionDetailsKeepLongNamesAndEveryVersionInsideABoundedScroller() throws {
        let inventory = try SourcesFixture.inventory(long: true), entry = PackageEntry(try #require(inventory.packages.first))
        for (name, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            let host = NSHostingView(rootView: PackageVersionsView(entry: entry).environment(\.colorScheme, scheme))
            host.frame = CGRect(x: 0, y: 0, width: 390, height: 340)
            let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
            window.appearance = NSAppearance(named: name == "dark" ? .darkAqua : .aqua); window.contentView = host
            defer { window.contentView = nil }; window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
            let scroll = try #require(SourcesFixture.views(host).compactMap { $0 as? NSScrollView }.first)
            #expect(host.bounds.size == CGSize(width: 390, height: 340))
            #expect((scroll.documentView?.bounds.height ?? 0) > scroll.contentSize.height)
            try render(host, name: "sources-versions-\(name)")
        }
    }
    private func render(_ host: NSView, name: String) throws {
        if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
            let png = try #require(bitmap.representation(using: .png, properties: [:]))
            try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
            try png.write(to: URL(fileURLWithPath: directory).appendingPathComponent(name + ".png"))
        }
    }
}
