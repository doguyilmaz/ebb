import AppKit
import EbbCore
import SwiftUI
import Testing
@testable import EbbDesktop

@MainActor
struct RestoreNoticeLayoutTests {
    @Test func followupNoticesStayCompactAndReadableInBothAppearances() throws {
        for (appearance, scheme) in [("light", ColorScheme.light), ("dark", ColorScheme.dark)] {
            for variant in ["receipt", "scan", "both", "long", "busy"] {
                let path = variant == "long" ? "/SampleDisk/Projects/" + String(repeating: "Müşteri arşivi 東京 — ", count: 10) + "/Archive.data" : "/SampleDisk/Projects/Archive.data"
                let receiptSaved = variant == "scan" || variant == "busy"
                let result = RestoreResult(operation: .init(id: "undo-file", planId: "plan", path: path, action: "undo", time: "2026-11-14T12:00:00Z", result: "done", logError: receiptSaved ? nil : "fixture receipt failure"), receiptSaved: receiptSaved, scanError: variant == "receipt" || variant == "long" ? nil : "fixture scan save failure")
                let host = NSHostingView(rootView: RestoreNoticeView(result: result, reveal: {}, scan: {}, done: {}, canScan: variant != "busy").font(EbbTheme.body()).foregroundStyle(EbbTheme.ink).buttonStyle(EbbButtonStyle()).environment(\.colorScheme, scheme).background(EbbTheme.paper))
                #expect(host.fittingSize.width == 390)
                #expect(host.fittingSize.height < 440)
                host.frame = CGRect(origin: .zero, size: host.fittingSize)
                let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
                window.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua); window.contentView = host
                defer { window.contentView = nil }
                window.layoutIfNeeded(); host.layoutSubtreeIfNeeded()
                print("RESTORE_NOTICE_LAYOUT \(variant) \(appearance) width=\(host.bounds.width) height=\(host.bounds.height)")
                if let directory = ProcessInfo.processInfo.environment["EBB_QA_RENDER_DIR"] {
                    let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds)); host.cacheDisplay(in: host.bounds, to: bitmap)
                    let png = try #require(bitmap.representation(using: .png, properties: [:]))
                    try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
                    try png.write(to: URL(fileURLWithPath: directory).appendingPathComponent("restore-notice-\(variant)-\(appearance).png"))
                }
            }
        }
    }
}
