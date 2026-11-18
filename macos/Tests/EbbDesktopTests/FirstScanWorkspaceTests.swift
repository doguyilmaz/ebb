import AppKit
import EbbCore
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class FirstScanWorkspaceTests: XCTestCase {
    func testFirstScanKeepsItsWelcomeAnchorsAndReportsWorkInPlace() async throws {
        let store = EbbStore()
        store.status = status()
        let (host, window) = AppLibraryFixture.mount(EbbWorkspaceView(store: store), size: CGSize(width: 1200, height: 740))
        defer { window.contentView = nil }
        let footer = CGRect(x: 88, y: 704, width: 390, height: 36)
        let welcome = CGRect(x: 265, y: 165, width: 740, height: 390)
        let heading = "See what is taking up space"
        let idle = try RenderedViewText.frames(in: host, labels: [heading, "Start scan"], region: welcome)
        let initialHeading = try XCTUnwrap(idle[heading])
        let headingTop = try XCTUnwrap(RenderedHeadingPixels.topEdges(in: host, headings: [initialHeading]).first)
        let headingStart = try XCTUnwrap(RenderedHeadingPixels.leadingEdges(in: host, headings: [initialHeading]).first)
        let initialAction = try XCTUnwrap(idle["Start scan"])
        let initialFooter = try XCTUnwrap(try RenderedViewText.frames(in: host, labels: ["Ready to scan"], region: footer)["Ready to scan"])
        let divider = CGRect(x: 510, y: 701, width: 190, height: 6)
        func dividerPixels() throws -> Data {
            let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            return try RenderedViewPixels.bytes(in: bitmap, pointSize: host.bounds.size, topRect: divider)
        }
        let initialDivider = try dividerPixels()

        func check(_ feedback: String, action: String? = nil, stage: String) throws {
            host.layoutSubtreeIfNeeded()
            let current = try RenderedViewText.frames(in: host, labels: [heading, feedback, action ?? feedback], region: welcome)
            XCTAssertNotNil(current[feedback], "Welcome: \(stage)")
            if let action {
                if let frame = current[action] { XCTAssertEqual(frame.midY, initialAction.midY, accuracy: 2, stage) }
                else { XCTFail("Missing action \(action): \(stage)") }
            }
            XCTAssertNotNil(current[heading], stage)
            XCTAssertEqual(try RenderedHeadingPixels.leadingEdges(in: host, headings: [initialHeading]).first, headingStart, stage)
            XCTAssertEqual(try RenderedHeadingPixels.topEdges(in: host, headings: [initialHeading]).first, headingTop, stage)
            if let label = try RenderedViewText.frames(in: host, labels: [feedback], region: footer)[feedback] {
                XCTAssertEqual(label.midY, initialFooter.midY, accuracy: 2, stage)
            } else { XCTFail("Footer: \(stage)") }
            XCTAssertEqual(try dividerPixels(), initialDivider, "Footer divider: \(stage)")
            if let directory = ProcessInfo.processInfo.environment["EBB_FIRST_SCAN_RENDER_DIR"] {
                let bitmap = try XCTUnwrap(host.bitmapImageRepForCachingDisplay(in: host.bounds))
                host.cacheDisplay(in: host.bounds, to: bitmap)
                try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: directory).appendingPathComponent(stage + ".png"))
            }
        }

        store.liveScan.command = .starting(.full, root: "/Owned samples")
        try check("Starting full scan", stage: "starting")
        store.accept(status(running: true))
        store.liveScan.command = .idle
        store.progress = .init(files: 340, phase: "walking")
        try check("340 files", action: "Stop scan", stage: "walking")
        store.progress = .init(files: 340, phase: "analyzing")
        try check("Preparing your results", action: "Stop scan", stage: "analyzing")
        store.liveScan.command = .stopping
        try check("Stopping scan", stage: "stopping")
        store.liveScan.stopRequested = true
        store.accept(status())
        store.liveScan.command = .idle
        try check("Scan stopped", action: "Start scan", stage: "stopped")
        XCTAssertNil(store.status?.last)

        store.accept(status(last: .init(id: "first", time: "2026-11-18T05:50:00Z", root: "/Owned samples", used: 400, free: 600, files: 340)))
        host.layoutSubtreeIfNeeded()
        let saved = try RenderedViewText.frames(in: host, labels: [heading, "What is taking up space"])
        XCTAssertNil(saved[heading])
        XCTAssertNotNil(saved["What is taking up space"])
        await store.stop()
    }

    private func status(running: Bool = false, last: Meta? = nil) -> Status {
        Status(version: "1.0.0", scan: .init(running: running, root: running ? "/Owned samples" : nil),
               last: last, defaultRoot: "/Owned samples", fullDiskAccess: true, access: .init(kind: "full"), askAvailable: false, sandboxed: false)
    }
}
