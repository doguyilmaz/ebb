import AppKit
import SwiftUI

@MainActor
final class CommandSearchCoordinator: NSObject, NSWindowDelegate {
    weak var store: EbbStore?
    weak var button: CommandSearchButton?
    weak var workspaceWindow: NSWindow?
    var appearance: NSAppearance?
    private var panel: CommandSearchPanel?
    init(store: EbbStore) { self.store = store }

    @objc func toggle(_ sender: NSButton) {
        guard let store else { return }
        if !store.showCommands {
            guard let window = button?.window, window.attachedSheet == nil else { return }
            store.commandSearchOwner = window
        }
        store.showCommands.toggle()
        updatePresentation()
    }

    func updatePresentation() {
        guard let store else { return }
        if let window = button?.window { workspaceWindow = window }
        if let appearance { panel?.appearance = appearance }
        if store.showCommands {
            guard panel == nil, let parent = button?.window, parent.isVisible else { return }
            if let owner = store.commandSearchOwner {
                guard owner === parent else { return }
            } else {
                guard parent.isMainWindow || parent.isKeyWindow else { return }
                store.commandSearchOwner = parent
            }
            guard parent.attachedSheet == nil else {
                store.commandSearchOwner = nil
                store.showCommands = false
                return
            }
            let size = CommandSearchPanel.contentSize
            let search = CommandSearchPanel(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
            search.title = "Search ebb"
            search.isFloatingPanel = true
            search.hidesOnDeactivate = true
            search.isReleasedWhenClosed = false
            search.isMovableByWindowBackground = true
            search.level = .floating
            search.collectionBehavior = [.transient, .fullScreenAuxiliary]
            search.isOpaque = false
            search.backgroundColor = .clear
            search.hasShadow = true
            search.appearance = appearance ?? parent.effectiveAppearance
            search.delegate = self
            let host = NSHostingController(rootView: EbbCommandPalette(store: store))
            search.installContent(host, size: size)
            host.view.wantsLayer = true
            host.view.layer?.cornerRadius = 14
            host.view.layer?.masksToBounds = true
            let screen = parent.screen?.visibleFrame ?? parent.frame
            search.setFrameOrigin(CommandSearchPanel.origin(size: size, parent: parent.frame, screen: screen))
            panel = search
            parent.addChildWindow(search, ordered: .above)
            NSApp.activate(ignoringOtherApps: true)
            search.makeKeyAndOrderFront(nil)
            search.focusSearch()
        } else { panel?.close() }
    }

    func windowDidResignKey(_ notification: Notification) {
        guard let current = notification.object as? NSWindow, current === panel else { return }
        current.close()
    }

    func windowWillClose(_ notification: Notification) {
        guard let current = notification.object as? CommandSearchPanel, current === panel else { return }
        let parent = current.parent
        panel = nil
        current.parent?.removeChildWindow(current)
        current.contentViewController = nil
        if let parent, store?.commandSearchOwner === parent {
            store?.commandSearchOwner = nil
            store?.showCommands = false
            store?.finishPaletteDismissal()
        }
    }

    func dismantle() {
        let ownsSearch = workspaceWindow != nil && store?.commandSearchOwner === workspaceWindow
        if let current = panel {
            current.delegate = nil
            current.parent?.removeChildWindow(current)
            current.close()
            current.contentViewController = nil
        }
        panel = nil
        if ownsSearch {
            store?.commandSearchOwner = nil
            store?.showCommands = false
            store?.pendingPaletteDestination = nil
        }
    }
}
