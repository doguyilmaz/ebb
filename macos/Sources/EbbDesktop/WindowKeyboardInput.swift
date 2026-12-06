import AppKit
import SwiftUI

/// Tracks input in the owning window without changing its native responder.
struct WindowKeyboardInput: NSViewRepresentable {
    @MainActor
    final class State: ObservableObject {
        @Published var usesKeyboard = false
        weak var forwardingWindow: NSWindow?
    }

    let state: State

    func makeNSView(context: Context) -> ObserverView { ObserverView() }

    func updateNSView(_ view: ObserverView, context: Context) {
        view.state = state
    }

    static func dismantleNSView(_ view: ObserverView, coordinator: ()) {
        view.removeMonitor()
        view.state = nil
    }

    final class ObserverView: NSView {
        weak var state: State?
        private var monitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            removeMonitor()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] event in
                guard let self, let window = self.window, let state = self.state else { return event }
                // An attached popover can receive input addressed to its owner.
                let fromOwner = window.isVisible && state.forwardingWindow.map { event.window === $0 } == true
                guard event.window === window || fromOwner else { return event }
                let keyboard = event.type == .keyDown
                // Command shortcuts can run without moving keyboard focus.
                if (!keyboard || !event.modifierFlags.contains(.command)), state.usesKeyboard != keyboard {
                    state.usesKeyboard = keyboard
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
