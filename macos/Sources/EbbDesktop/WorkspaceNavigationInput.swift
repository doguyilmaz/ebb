import AppKit
import SwiftUI

/// AppKit can give the first button focus when a window opens. Draw the rail's
/// keyboard outline only after keyboard input in this workspace window.
struct WorkspaceNavigationInput: NSViewRepresentable {
    @Binding var usesKeyboard: Bool

    func makeNSView(context: Context) -> ObserverView { ObserverView() }

    func updateNSView(_ view: ObserverView, context: Context) {
        view.usesKeyboard = $usesKeyboard
    }

    static func dismantleNSView(_ view: ObserverView, coordinator: ()) {
        view.removeMonitor()
        view.usesKeyboard = .constant(false)
    }

    final class ObserverView: NSView {
        var usesKeyboard = Binding.constant(false)
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            removeMonitor()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] event in
                if let self, let window = self.window, event.window === window {
                    // Command shortcuts can navigate without moving keyboard focus into the rail.
                    let keyboard = event.type == .keyDown
                    if (!keyboard || !event.modifierFlags.contains(.command)), self.usesKeyboard.wrappedValue != keyboard {
                        self.usesKeyboard.wrappedValue = keyboard
                    }
                }
                return event
            }
        }

        func removeMonitor() {
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
        }
    }
}
