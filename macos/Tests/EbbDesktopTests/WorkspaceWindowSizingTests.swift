import AppKit
import XCTest
@testable import EbbDesktop

final class WorkspaceWindowSizingTests: XCTestCase {
    func testDefaultSizeUsesTheAvailableDisplayWithinWorkspaceBounds() {
        XCTAssertEqual(WorkspaceWindowSizing.preferredSize(in: CGSize(width: 3440, height: 1400)),
                       CGSize(width: 1380, height: 900))
        XCTAssertEqual(WorkspaceWindowSizing.preferredSize(in: CGSize(width: 1366, height: 850)),
                       CGSize(width: 1326, height: 790))
        XCTAssertEqual(WorkspaceWindowSizing.preferredSize(in: CGSize(width: 1200, height: 768)),
                       CGSize(width: 1200, height: 740))
    }

    @MainActor
    func testAttachingWorkspacePreservesPlacedFrameAndDisablesOrderingAnimation() {
        _ = NSApplication.shared
        let window = NSWindow(contentRect: NSRect(x: 40, y: 80, width: 1200, height: 740),
                              styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        let placedFrame = window.frame
        window.animationBehavior = .documentWindow
        window.contentView = WorkspaceWindowNSView()
        defer { window.contentView = nil }

        XCTAssertEqual(window.animationBehavior, .none)
        XCTAssertEqual(window.frame, placedFrame)
    }
}
