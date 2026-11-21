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
    private var observedWindow: ObjectIdentifier?
    private var clearedOnShow = false

    deinit { NotificationCenter.default.removeObserver(self) }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self)
        guard let window else {
            observedWindow = nil
            clearedOnShow = false
            return
        }
        let id = ObjectIdentifier(window)
        if observedWindow != id {
            observedWindow = id
            clearedOnShow = false
        }
        guard !clearedOnShow else { return }
        NotificationCenter.default.addObserver(self, selector: #selector(popoverDidShow(_:)), name: NSPopover.didShowNotification, object: nil)
        if window.isKeyWindow {
            scheduleFocusClear(for: window)
        } else {
            NotificationCenter.default.addObserver(self, selector: #selector(windowDidBecomeKey(_:)), name: NSWindow.didBecomeKeyNotification, object: window)
        }
    }

    @objc private func windowDidBecomeKey(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === self.window else { return }
        NotificationCenter.default.removeObserver(self, name: NSWindow.didBecomeKeyNotification, object: window)
        scheduleFocusClear(for: window)
    }

    @objc private func popoverDidShow(_ notification: Notification) {
        guard let popover = notification.object as? NSPopover,
              let window, popover.contentViewController?.view.window === window else { return }
        clearedOnShow = true
        NotificationCenter.default.removeObserver(self)
        scheduleFocusClear(for: window)
    }

    private func scheduleFocusClear(for window: NSWindow) {
        window.makeFirstResponder(nil)
        DispatchQueue.main.async { [weak self, weak window] in
            guard let self, let window, self.window === window, window.isKeyWindow else { return }
            window.makeFirstResponder(nil)
        }
    }
}
