import AppKit
import EbbRuntime
import SwiftUI
import Testing
@testable import EbbDesktop
@testable import EbbRuntime

@MainActor
struct BrewCaskLayoutTests {
    @Test func caskReviewKeepsManyLongAppLocationsBoundedInBothAppearances() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("ebb-cask-review-" + UUID().uuidString).resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true); defer { try? FileManager.default.removeItem(at: root) }
        let paths = (0..<8).map { root.appendingPathComponent("Client archive İstanbul 東京 /Workspace tools \($0).app").path }
        for path in paths { try createBundle(path) }
        let cask: [String: Any] = ["token": "owned-studio", "name": ["Studio workspace collection"], "installed": "1.0.0", "version": "2.0.0", "sha256": String(repeating: "a", count: 64), "outdated": true, "pinned": false, "disabled": false, "caveats": String(repeating: "Owned package note. ", count: 200), "artifacts": paths.map { ["app": ["Studio.app"], "target": $0] as [String: Any] }]
        let inventory = try BrewInventory.decode(JSONSerialization.data(withJSONObject: ["formulae": [], "casks": [cask]]), executable: "/opt/homebrew/bin/brew")
        let package = try #require(inventory.packages.first)
        for (name, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            var size: CGSize?
            for variant in ["closed", "checking", "running", "missing", "demo", "busy"] {
                if variant == "missing" { try FileManager.default.removeItem(atPath: paths[0]) }
                else if !FileManager.default.fileExists(atPath: paths[0]) { try createBundle(paths[0]) }
                let applications = try BrewApplicationReader.read(paths)
                let review = BrewReview(executable: inventory.executable, package: package, applications: applications)
                let running = variant == "running" ? [BrewRunningApplication(path: paths[0], bundleID: nil, name: "Owned Studio")] : []
                let host = NSHostingView(rootView: BrewReviewView(review: review, allowed: variant != "demo" && variant != "busy", running: running, checkingActivity: variant == "checking", quit: {}, run: {}).font(EbbTheme.body).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme))
                host.frame.size = host.fittingSize
                let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false); window.appearance = NSAppearance(named: name == "dark" ? .darkAqua : .aqua); window.contentView = host
                defer { window.contentView = nil }; window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                #expect(host.bounds.width == 550 && host.bounds.height <= 680)
                if let size { #expect(host.bounds.size == size) } else { size = host.bounds.size }
                let scrollers = SourcesFixture.views(host).compactMap { $0 as? NSScrollView }
                #expect(scrollers.count == 1 && scrollers.contains { ($0.documentView?.bounds.height ?? 0) > $0.contentSize.height })
                #expect(scrollers.allSatisfy { $0.scrollerStyle == .overlay && $0.verticalScroller?.controlSize == .small })
                if variant == "checking" {
                    let list = try #require(scrollers.first { ($0.documentView?.bounds.height ?? 0) > $0.contentSize.height })
                    let viewport = list.convert(list.bounds, to: host)
                    // Inspect only the status column beneath the instructions,
                    // where "Keep these apps closed" is valid during a check.
                    let statuses = CGRect(x: viewport.maxX - 100, y: viewport.maxY - 117, width: 100, height: 117)
                    let printed = try RenderedViewText.frames(in: host, labels: ["Checking", "Closed"], region: statuses)
                    #expect(printed["Checking"] != nil && printed["Closed"] == nil)
                    let decision = try RenderedViewText.frames(in: host, labels: ["Checking running apps", "Update package", "Go back"])
                    #expect(decision.count == 3)
                }
                if variant == "running" {
                    let decision = try RenderedViewText.frames(in: host, labels: ["Close the running apps before continuing.", "Quit apps", "Update package"])
                    #expect(decision.count == 3)
                    let scroll = try #require(scrollers.first)
                    let end = try #require(scroll.documentView).bounds.height - scroll.contentSize.height
                    scroll.contentView.scroll(to: NSPoint(x: 0, y: end))
                    scroll.reflectScrolledClipView(scroll.contentView)
                    host.layoutSubtreeIfNeeded()
                    let final = try RenderedViewText.frames(in: host, labels: ["Workspace tools 7", "Quit apps", "Homebrew installation", "Update package"])
                    #expect(final.count == 4)
                }
                print("CASK_REVIEW_LAYOUT \(variant) \(name) size=\(host.bounds.size)")
                try render(host, name: "cask-review-\(variant)-\(name)")
            }
        }
        for width in [900.0, 1112.0] {
            for (name, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
                // The inspector is rendered directly; the inventory/list workspace
                // geometry is covered separately by BrewLayoutTests.
                let host = NSHostingView(rootView: BrewPackageInspector(package: package, enabled: true, reveal: { _ in }, review: {}).frame(width: width - 345, height: 574).font(EbbTheme.body).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper))
                host.frame = CGRect(x: 0, y: 0, width: width - 345, height: 574)
                let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false); window.appearance = NSAppearance(named: name == "dark" ? .darkAqua : .aqua); window.contentView = host
                defer { window.contentView = nil }; window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                try render(host, name: "cask-inspector-\(name)-\(Int(width))")
            }
        }
    }
    @Test func packageNotesStaySelectableInsideABoundedScroller() throws {
        for (name, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            let host = NSHostingView(rootView: BrewPackageNotes(text: String(repeating: "Owned package note for this test.\n", count: 500)).environment(\.colorScheme, scheme))
            host.frame = CGRect(x: 0, y: 0, width: 440, height: 280)
            let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false); window.appearance = NSAppearance(named: name == "dark" ? .darkAqua : .aqua); window.contentView = host
            defer { window.contentView = nil }; window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
            let scroll = try #require(SourcesFixture.views(host).compactMap { $0 as? NSScrollView }.first)
            #expect((scroll.documentView?.bounds.height ?? 0) > scroll.contentSize.height)
            #expect(scroll.scrollerStyle == .overlay && scroll.verticalScroller?.controlSize == .small)
            try render(host, name: "cask-notes-\(name)")
        }
    }
    private func createBundle(_ path: String) throws {
        let contents = URL(fileURLWithPath: path).appendingPathComponent("Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let plist = try PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier": "com.example.owned-workspace", "CFBundleShortVersionString": "1.0.0"], format: .binary, options: 0)
        try plist.write(to: contents.appendingPathComponent("Info.plist"))
    }
    private func render(_ host: NSView, name: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["EBB_CASK_QA_RENDER_DIR"] else { return }
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
        let png = try #require(bitmap.representation(using: .png, properties: [:])); try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        try png.write(to: URL(fileURLWithPath: directory).appendingPathComponent(name + ".png"))
    }
}
