import AppKit
import SwiftUI

struct PopoverInitialFocusReset: ViewModifier {
    var enabled = true

    func body(content: Content) -> some View {
        content.background {
            if enabled {
                PopoverInitialFocusAnchor()
                    .frame(width: 0, height: 0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}

private struct PopoverInitialFocusAnchor: NSViewRepresentable {
    func makeNSView(context: Context) -> PopoverInitialFocusView { PopoverInitialFocusView() }
    func updateNSView(_ nsView: PopoverInitialFocusView, context: Context) {}
}

private final class PopoverInitialFocusView: NSView {
    private var clearedWindow: ObjectIdentifier?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self, name: NSWindow.didBecomeKeyNotification, object: nil)
        guard let window else {
            clearedWindow = nil
            return
        }
        let id = ObjectIdentifier(window)
        guard clearedWindow != id else { return }
        if window.isKeyWindow {
            clearInitialFocus(for: window, id: id)
        } else {
            NotificationCenter.default.addObserver(self, selector: #selector(windowDidBecomeKey(_:)), name: NSWindow.didBecomeKeyNotification, object: window)
        }
    }

    @objc private func windowDidBecomeKey(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === self.window else { return }
        clearInitialFocus(for: window, id: ObjectIdentifier(window))
    }

    private func clearInitialFocus(for window: NSWindow, id: ObjectIdentifier) {
        NotificationCenter.default.removeObserver(self, name: NSWindow.didBecomeKeyNotification, object: window)
        clearedWindow = id
        window.makeFirstResponder(nil)
        DispatchQueue.main.async { [weak self, weak window] in
            guard let self, let window, self.window === window, window.isKeyWindow else { return }
            window.makeFirstResponder(nil)
        }
    }
}
