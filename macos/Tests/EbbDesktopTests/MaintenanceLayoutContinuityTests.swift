import AppKit
import EbbRuntime
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class MaintenanceLayoutContinuityTests: XCTestCase {
    func testSamePageKeepsTaskActionsAndViewportFixedAcrossOperationStates() async throws {
        let gate = ReviewResponseGate(endpoint: "refresh")
        let state = MaintenanceState(operation: { _ in await gate.pause("refresh") })
        let store = EbbStore(maintenanceState: state)
        let host = NSHostingView(rootView: MaintenanceView(store: store).frame(width: 900, height: 704))
        host.frame = NSRect(x: 0, y: 0, width: 900, height: 704)
        let window = NSWindow(contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        defer { window.contentView = nil }
        host.layoutSubtreeIfNeeded()
        let scroll = try XCTUnwrap(SourcesFixture.views(host).compactMap { $0 as? NSScrollView }.first)
        let document = try XCTUnwrap(scroll.documentView)
        let originalSize = document.bounds.size, originalViewport = scroll.frame
        let labels = ["Finder previews", "Spotlight search", "Review refresh", "Choose folder", "Background helpers"]
        let originalFrames = try RenderedViewText.frames(in: host, labels: labels)
        let originalFolderEdge = try folderActionEdge(in: host, frames: originalFrames)
        XCTAssertEqual(originalFrames["Review refresh"]?.midY ?? -1, originalFrames["Choose folder"]?.midY ?? -2, accuracy: 1)
        XCTAssertLessThanOrEqual(document.bounds.height, scroll.contentSize.height, "Initial Maintenance content fits without scrolling")
        let work = Task { await state.run() }
        await gate.waitUntilHeld()
        do {
            try check("Refreshing generated previews", in: host, scroll: scroll, document: document,
                      size: originalSize, viewport: originalViewport, labels: labels, frames: originalFrames, folderEdge: originalFolderEdge)
            state.requestStop()
            try check("Stopping the refresh", in: host, scroll: scroll, document: document,
                      size: originalSize, viewport: originalViewport, labels: labels, frames: originalFrames, folderEdge: originalFolderEdge)
            await gate.release(); await work.value
            try check("Refresh stopped", in: host, scroll: scroll, document: document,
                      size: originalSize, viewport: originalViewport, labels: labels, frames: originalFrames, folderEdge: originalFolderEdge)
            await state.run()
            try check("Refresh requested", in: host, scroll: scroll, document: document,
                      size: originalSize, viewport: originalViewport, labels: labels, frames: originalFrames, folderEdge: originalFolderEdge)
        } catch {
            state.requestStop(); await gate.release(); await work.value
            throw error
        }
    }

    private func check(_ status: String, in host: NSView, scroll: NSScrollView, document: NSView,
                       size: NSSize, viewport: NSRect, labels: [String], frames: [String: CGRect], folderEdge: CGFloat) throws {
        host.layoutSubtreeIfNeeded()
        XCTAssertTrue(SourcesFixture.views(host).contains { $0 === scroll })
        XCTAssertTrue(scroll.documentView === document)
        XCTAssertEqual(scroll.frame, viewport)
        XCTAssertEqual(document.bounds.size, size)
        let current = try RenderedViewText.frames(in: host, labels: labels + [status])
        XCTAssertEqual(try folderActionEdge(in: host, frames: current), folderEdge, accuracy: 1)
        for label in labels {
            let before = try XCTUnwrap(frames[label], label), after = try XCTUnwrap(current[label], label)
            if label != "Choose folder" { XCTAssertEqual(after.minX, before.minX, accuracy: 1, label) }
            XCTAssertEqual(after.minY, before.minY, accuracy: 1, label)
            XCTAssertTrue(host.bounds.contains(after), label)
        }
        XCTAssertNotNil(current[status], "The new state must actually be rendered, not merely retained in the model")
    }

    // Vision can report the same button text with a different leading box.
    private func folderActionEdge(in host: NSView, frames: [String: CGRect]) throws -> CGFloat {
        let box = try XCTUnwrap(frames["Choose folder"])
        return try RenderedHeadingPixels.trailingEdges(in: host, headings: [box], minimumContrast: 0.16)[0]
    }
}
