import AppKit
import SwiftUI
import XCTest
@testable import EbbDesktop

@MainActor
final class PopoverFocusOwnershipTests: XCTestCase {
    func testShowAndKeyNotificationsKeepTheChosenNativeResponderInEitherOrder() async throws {
        for shownFirst in [false, true] {
            let window = FocusWindow(contentRect: NSRect(x: 0, y: 0, width: 460, height: 540),
                                     styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            let store = EbbStore()
            let controller = NSHostingController(rootView: QuickActionsPanel(store: store) { _ in })
            let popover = NSPopover()
            popover.contentViewController = controller
            let contents = NSView(frame: window.contentLayoutRect)
            window.contentView = contents
            controller.view.frame = NSRect(x: 0, y: 40, width: 440, height: 500)
            contents.addSubview(controller.view)
            let control = NSTextField(frame: NSRect(x: 16, y: 10, width: 240, height: 24))
            control.stringValue = "User input"
            contents.addSubview(control)
            controller.view.layoutSubtreeIfNeeded()
            defer { popover.contentViewController = nil; window.contentView = nil; window.close() }

            if !shownFirst {
                window.fixtureIsKey = true
                NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: window)
            }
            XCTAssertTrue(window.makeFirstResponder(control))
            let responder = try XCTUnwrap(control.currentEditor())
            responder.selectedRange = NSRange(location: 5, length: 5)
            NotificationCenter.default.post(name: NSPopover.didShowNotification, object: popover)
            if shownFirst {
                window.fixtureIsKey = true
                NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: window)
            }
            await withCheckedContinuation { (drained: CheckedContinuation<Void, Never>) in
                DispatchQueue.main.async { drained.resume() }
            }
            XCTAssertTrue(window.firstResponder === responder, "Focus must survive notification order shownFirst=\(shownFirst)")
            XCTAssertEqual(responder.selectedRange, NSRange(location: 5, length: 5))
        }
    }

    private final class FocusWindow: NSWindow {
        var fixtureIsKey = false
        override var isKeyWindow: Bool { fixtureIsKey }
    }
}
