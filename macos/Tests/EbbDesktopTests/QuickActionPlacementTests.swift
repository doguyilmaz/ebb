import AppKit
import XCTest
@testable import EbbDesktop

@MainActor
final class QuickActionPlacementTests: XCTestCase {
    func testNativePopoverKeepsContentOnScreenAtTrailingWindowEdge() async throws {
        guard ProcessInfo.processInfo.environment["EBB_TEST_VISIBLE_POPOVERS"] == "1" else {
            throw XCTSkip("Opt in to visible native presentation with EBB_TEST_VISIBLE_POPOVERS=1")
        }
        let screen = try XCTUnwrap(NSScreen.main).visibleFrame
        var measurements: [[String: Any]] = []
        for trailingInset in [CGFloat(0), 180] {
            let owner = NSWindow(contentRect: NSRect(x: screen.minX + 20, y: screen.minY + 20,
                                                     width: min(1100, screen.width - 40), height: min(700, screen.height - 60)),
                                 styleMask: [.titled, .closable], backing: .buffered, defer: false)
            owner.isReleasedWhenClosed = false
            owner.setFrameTopLeftPoint(NSPoint(x: screen.maxX - owner.frame.width - trailingInset, y: screen.maxY - 10))
            let content = try XCTUnwrap(owner.contentView)
            let button = NSButton(frame: NSRect(x: content.bounds.maxX - 150, y: content.bounds.maxY - 36, width: 140, height: 28))
            content.addSubview(button)
            let popover = NSPopover(), store = EbbStore()
            let coordinator = QuickActionsCoordinator(store: store, popover: popover)
            defer { coordinator.detach(); owner.orderOut(nil); owner.contentView = nil; owner.close() }
            owner.orderFront(nil)
            let shown = expectation(forNotification: NSPopover.didShowNotification, object: popover)
            coordinator.toggle(button)
            await fulfillment(of: [shown], timeout: 3)
            let view = try XCTUnwrap(popover.contentViewController?.view)
            let panel = try XCTUnwrap(view.window)
            let bounds = panel.convertToScreen(view.convert(view.bounds, to: nil))
            let visibleScreen = try XCTUnwrap(panel.screen).visibleFrame
            XCTAssertTrue(visibleScreen.insetBy(dx: -1, dy: -1).contains(bounds), "Content must remain inside the visible screen: \(bounds), screen: \(visibleScreen)")
            XCTAssertEqual(bounds.width, QuickActionsPanel.width, accuracy: 1)
            measurements.append(["trailingInset": trailingInset, "owner": NSStringFromRect(owner.frame),
                                 "screen": NSStringFromRect(visibleScreen), "content": NSStringFromRect(bounds),
                                 "outsideOwner": !owner.frame.contains(bounds)])
        }
        if let output = ProcessInfo.processInfo.environment["EBB_POPOVER_MEASUREMENTS"] {
            try JSONSerialization.data(withJSONObject: measurements, options: [.prettyPrinted, .sortedKeys])
                .write(to: URL(fileURLWithPath: output))
        }
    }
}
