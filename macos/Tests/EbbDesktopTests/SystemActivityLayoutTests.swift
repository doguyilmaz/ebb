import AppKit
import EbbRuntime
import SwiftUI
import Testing
@testable import EbbDesktop

@MainActor
struct SystemActivityLayoutTests {
    @Test func activityPanelsAndExpandedChartsRenderAtTheDeclaredMinimum() throws {
        var history = SystemActivityHistory()
        for index in 1...60 { history.append(.init(SystemActivityFixture.snapshot(Double(index) * 2))) }
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            for fixture in ["normal", "first", "paused", "unavailable", "unavailable-stale", "long", "expanded"] {
                let snapshot = fixture == "first" || fixture == "unavailable" ? nil : SystemActivityFixture.snapshot(120, longName: fixture == "long")
                let phase: SystemActivityPhase = fixture == "first" ? .loading : fixture == "paused" ? .paused : fixture.hasPrefix("unavailable") ? .unavailable("macOS isn’t providing activity readings right now. Try again in a moment.") : .live
                let panel = SystemActivityPanel(snapshot: snapshot, history: snapshot == nil ? .init() : history, phase: phase, paused: fixture == "paused", togglePause: {}, retry: {}, expanded: fixture == "expanded" ? .disk : nil)
                let host = NSHostingView(rootView: panel.frame(width: 1112, height: 704).environment(\.colorScheme, scheme).background(EbbTheme.paper))
                try render(host, size: NSSize(width: 1112, height: 704), name: "system-activity-\(fixture)-\(appearance)", appearance: appearance)
                if fixture == "normal" || fixture == "long" || fixture == "paused" || fixture == "unavailable-stale" {
                    let scroll = try #require(scrollView(in: host))
                    #expect(scroll.contentView.bounds.height >= 228, "At least six process rows must remain usable at the workspace minimum")
                    print("SYSTEM_ACTIVITY_LAYOUT \(fixture) \(appearance) processHeight=\(scroll.contentView.bounds.height)")
                }
            }
            let memory = try #require(SystemActivityFixture.snapshot().memory)
            let host = NSHostingView(rootView: SystemActivityMemoryGuide(memory: memory).environment(\.colorScheme, scheme).background(EbbTheme.panel))
            #expect(host.fittingSize.height < 420)
            try render(host, size: host.fittingSize, name: "system-activity-memory-guide-\(appearance)", appearance: appearance)
        }
    }

    @Test func currentDiskAndNetworkFailuresStayVisibleWhenEarlierGraphValuesRemain() throws {
        var history = SystemActivityHistory()
        history.append(.init(SystemActivityFixture.snapshot(8)))
        let latest = SystemActivityFixture.snapshot(10, cpuOnly: true)
        history.append(.init(latest))
        let panel = SystemActivityPanel(snapshot: latest, history: history, phase: .live, paused: false, togglePause: {}, retry: {})
        let (host, window) = AppLibraryFixture.mount(panel.background(EbbTheme.paper), size: CGSize(width: 1112, height: 704))
        defer { window.contentView = nil }
        let disk = CGRect(x: 556, y: 78, width: 265, height: 214)
        let network = disk.offsetBy(dx: 266, dy: 0)
        for region in [disk, network] {
            let label = "Reading unavailable"
            #expect(try RenderedViewText.frames(in: host, labels: [label], region: region)[label] != nil)
        }
    }

    private func scrollView(in view: NSView) -> NSScrollView? {
        if let scroll = view as? NSScrollView { return scroll }
        return view.subviews.lazy.compactMap { scrollView(in: $0) }.first
    }

    private func render(_ host: NSView, size: NSSize, name: String, appearance: String) throws {
        host.frame = NSRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua)
        window.contentView = host
        defer { window.contentView = nil }
        window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
        if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
            let rep = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: rep)
            let png = try #require(rep.representation(using: .png, properties: [:]))
            try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
            try png.write(to: URL(fileURLWithPath: directory).appendingPathComponent(name + ".png"))
        }
    }
}
