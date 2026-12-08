import AppKit
import EbbCore
import SwiftUI
import Testing
@testable import EbbDesktop

@MainActor
struct RestoreWorkspaceLayoutTests {
    @Test func restoreFollowupKeepsTheCleanupPaneGeometry() throws {
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            var initialFrame: CGRect?
            for hasNotice in [false, true] {
                let store = CleanupWorkspaceFixture.store()
                let client = try EbbClient(baseURL: #require(URL(string: "http://127.0.0.1:47439/api/v1")), token: "restore-layout")
                store.connection = .ready(client); store.section = .findings
                if hasNotice {
                    let result = RestoreResult(operation: .init(id: "undo-file", planId: "plan", path: "/SampleDisk/Archive.data", action: "undo", time: "2026-11-14T12:00:00Z", result: "done", logError: "fixture receipt failure"), receiptSaved: false, scanError: "fixture scan save failure")
                    store.restoreNotice = RestoreNotice(client: client, result: result)
                }
                let host = NSHostingView(rootView: EbbWorkspaceView(store: store).frame(width: 1200, height: 740).environment(\.colorScheme, scheme))
                host.frame = NSRect(x: 0, y: 0, width: 1200, height: 740)
                let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua); window.contentView = host
                defer { window.contentView = nil }
                window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                let outline = try #require(nativeViews(in: host).compactMap { $0 as? CleanupOutlineView }.first)
                let scroll = try #require(outline.enclosingScrollView)
                let frame = host.convert(scroll.bounds, from: scroll)
                #expect(scroll.contentView.bounds.height >= 400)
                if let initialFrame { #expect(frame == initialFrame) }
                else { initialFrame = frame }
                print("RESTORE_WORKSPACE_LAYOUT \(appearance) notice=\(hasNotice) listFrame=\(frame)")
                if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                    let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
                    let png = try #require(bitmap.representation(using: .png, properties: [:]))
                    try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
                    try png.write(to: URL(fileURLWithPath: directory).appendingPathComponent("restore-workspace-\(hasNotice ? "notice" : "normal")-\(appearance).png"))
                }
            }
        }
    }

    private func nativeViews(in view: NSView) -> [NSView] { [view] + view.subviews.flatMap { nativeViews(in: $0) } }
}
