import AppKit
import EbbRuntime
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class SystemActivityPressureLayoutTests: XCTestCase {
    func testPressureLabelsAndDetailsKeepTheNativeWorkspaceFramesStable() throws {
        var history = SystemActivityHistory()
        for index in 1...60 { history.append(.init(SystemActivityFixture.snapshot(Double(index) * 2))) }
        let states: [(String, SystemActivityMemoryPressure?)] = [("normal", .normal), ("warning", .warning), ("critical", .critical), ("unavailable", nil)]
        var frames: [String: CGRect] = [:], guideSizes: [String: CGSize] = [:]
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            for (name, pressure) in states {
                let snapshot = SystemActivityFixture.snapshot(120, pressure: pressure), label = pressure?.title ?? "Pressure unavailable"
                for width in [900.0, 1112.0] {
                    let panel = SystemActivityPanel(snapshot: snapshot, history: history, phase: .live, paused: false, togglePause: {}, retry: {})
                    let host = NSHostingView(rootView: panel.frame(width: width, height: 704).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper))
                    let window = mount(host, size: CGSize(width: width, height: 704), appearance: appearance)
                    defer { window.contentView = nil }
                    try render(host, name: "memory-pressure-\(name)-\(Int(width))-\(appearance)")
                    let words = try RenderedViewText.frames(in: host, labels: [label, "in use"])
                    XCTAssertNotNil(words[label], "Full pressure label must be readable in the native render")
                    XCTAssertNotNil(words["in use"], "The byte count must retain its meaning alongside pressure")
                    let scroll = try XCTUnwrap(SourcesFixture.views(host).compactMap { $0 as? NSScrollView }.first)
                    let frame = host.convert(scroll.bounds, from: scroll), key = "\(width)-\(appearance)"
                    if let previous = frames[key] { XCTAssertEqual(frame, previous) } else { frames[key] = frame }
                    XCTAssertGreaterThanOrEqual(scroll.contentView.bounds.height, 228)
                }
                let guide = NSHostingView(rootView: SystemActivityMemoryGuide(memory: try XCTUnwrap(snapshot.memory)).environment(\.colorScheme, scheme).background(EbbTheme.paper))
                let size = guide.fittingSize, window = mount(guide, size: size, appearance: appearance)
                defer { window.contentView = nil }
                try render(guide, name: "memory-pressure-guide-\(name)-\(appearance)")
                XCTAssertLessThan(size.height, 420)
                if let previous = guideSizes[appearance] { XCTAssertEqual(size, previous) } else { guideSizes[appearance] = size }
                let words = try RenderedViewText.frames(in: guide, labels: [label])
                XCTAssertNotNil(words[label])
            }
            for width in [900.0, 1112.0] {
                let panel = SystemActivityPanel(snapshot: SystemActivityFixture.snapshot(120, pressure: .critical), history: history, phase: .live, paused: false, togglePause: {}, retry: {}, expanded: .memory)
                let host = NSHostingView(rootView: panel.frame(width: width, height: 704).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper))
                let window = mount(host, size: CGSize(width: width, height: 704), appearance: appearance)
                defer { window.contentView = nil }
                try render(host, name: "memory-pressure-expanded-\(Int(width))-\(appearance)")
                let words = try RenderedViewText.frames(in: host, labels: ["High pressure", "in use"])
                XCTAssertNotNil(words["High pressure"])
                XCTAssertNotNil(words["in use"])
            }
        }
    }
    private func mount(_ host: NSView, size: CGSize, appearance: String) -> NSWindow {
        host.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua); window.contentView = host
        window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
        return window
    }
    private func render(_ host: NSView, name: String) throws {
        guard let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] else { return }
        let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
        let data = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
        try data.write(to: URL(fileURLWithPath: directory).appendingPathComponent(name + ".png"))
    }
}
