import AppKit
import SwiftUI

@MainActor
final class QuickActionsCoordinator: NSObject, NSPopoverDelegate {
    private weak var store: EbbStore?
    private weak var owner: NSWindow?
    private let popover: NSPopover
    private let input = WindowKeyboardInput.State()
    private var pending: QuickActionDestination?
    private var detached = false

    init(store: EbbStore, popover: NSPopover = NSPopover()) {
        self.store = store; self.popover = popover
        super.init()
        popover.behavior = .transient; popover.delegate = self
        popover.contentViewController = NSHostingController(rootView: QuickActionsPanel(store: store, input: input) { [weak self] in self?.choose($0) })
    }
    @objc func toggle(_ button: NSButton) {
        toggle(button, inputEvent: NSApp?.currentEvent?.type)
    }

    func toggle(_ button: NSButton, inputEvent: NSEvent.EventType?) {
        guard !detached else { return }
        if popover.isShown { popover.performClose(nil); return }
        guard let window = button.window, window.attachedSheet == nil else { return }
        owner = window; pending = nil
        input.forwardingWindow = window
        input.usesKeyboard = inputEvent == .keyDown || inputEvent == .keyUp
        popover.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if let view = popover.contentViewController?.view {
            view.layoutSubtreeIfNeeded(); popover.contentSize = view.fittingSize
        }
        var anchor: NSView = button, rect = button.bounds
        let width = popover.contentSize.width
        if width > 0, rect.width > 0, window.frame.width >= width + 24, let frameView = window.contentView?.superview {
            let inWindow = button.convert(rect, to: nil)
            let trailingMargin: CGFloat = 12
            let overflow = (inWindow.midX + width / 2) - (window.frame.width - trailingMargin)
            if overflow > 0 { anchor = frameView; rect = frameView.convert(inWindow.offsetBy(dx: -overflow, dy: 0), from: nil) }
        }
        popover.show(relativeTo: rect, of: anchor, preferredEdge: .maxY)
    }
    private func choose(_ destination: QuickActionDestination) {
        guard !detached, popover.isShown, pending == nil else { return }
        pending = destination; popover.performClose(nil)
    }
    func popoverDidClose(_ notification: Notification) {
        guard notification.object as? NSPopover === popover, !detached else { return }
        let destination = pending; pending = nil
        input.forwardingWindow = nil
        guard let store, let owner, owner.isVisible, owner.attachedSheet == nil else { return }
        // Native dismissal completion, not a timer, admits any following sheet.
        if case .search = destination {
            guard !store.showCommands else { return }
            store.commandSearchOwner = owner
        }
        destination?.perform(in: store)
    }
    func detach() {
        detached = true; pending = nil; popover.delegate = nil
        input.forwardingWindow = nil
        popover.animates = false; popover.performClose(nil)
        popover.contentViewController = nil; owner = nil; store = nil
    }
}
