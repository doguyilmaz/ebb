import AppKit
import QuartzCore
import SwiftUI

@MainActor
final class CommandSearchCoordinator: NSObject, NSWindowDelegate {
    weak var store: EbbStore?
    weak var button: CommandSearchButton?
    weak var workspaceWindow: NSWindow?
    var appearance: NSAppearance?
    var reduceMotion = false
    private var panel: CommandSearchPanel?
    private var isClosing = false
    init(store: EbbStore) { self.store = store }

    private var shouldReduceMotion: Bool {
        reduceMotion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    private func scaledTransform(_ scale: CGFloat, size: NSSize) -> CATransform3D {
        var transform = CATransform3DMakeTranslation(size.width / 2, size.height / 2, 0)
        transform = CATransform3DScale(transform, scale, scale, 1)
        return CATransform3DTranslate(transform, -size.width / 2, -size.height / 2, 0)
    }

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
            if isClosing, let closing = panel {
                isClosing = false
                store.pendingPaletteDestination = nil
                closing.delegate = nil
                closing.parent?.removeChildWindow(closing)
                closing.close()
                closing.contentViewController = nil
                panel = nil
            }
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
            host.view.layer?.cornerRadius = 18
            host.view.layer?.masksToBounds = true
            let screen = parent.screen?.visibleFrame ?? parent.frame
            search.setFrameOrigin(CommandSearchPanel.origin(size: size, parent: parent.frame, screen: screen))
            if !shouldReduceMotion { search.alphaValue = 0 }
            panel = search
            parent.addChildWindow(search, ordered: .above)
            NSApp.activate(ignoringOtherApps: true)
            search.makeKeyAndOrderFront(nil)
            search.focusSearch()
            if !shouldReduceMotion {
                if let layer = host.view.layer {
                    let scale = CABasicAnimation(keyPath: "transform")
                    scale.fromValue = scaledTransform(0.98, size: size)
                    scale.toValue = CATransform3DIdentity
                    scale.duration = EbbMotion.fadeDuration
                    scale.timingFunction = EbbMotion.timingFunction
                    layer.transform = CATransform3DIdentity
                    layer.add(scale, forKey: "paletteScale")
                }
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = EbbMotion.fadeDuration
                    context.timingFunction = EbbMotion.timingFunction
                    search.animator().alphaValue = 1
                }
            }
        } else { dismiss() }
    }

    private func dismiss() {
        guard let current = panel, !isClosing else { return }
        if shouldReduceMotion {
            current.close()
            return
        }
        isClosing = true
        if let layer = current.contentViewController?.view.layer {
            let target = scaledTransform(0.98, size: CommandSearchPanel.contentSize)
            let scale = CABasicAnimation(keyPath: "transform")
            scale.fromValue = layer.presentation()?.transform ?? CATransform3DIdentity
            scale.toValue = target
            scale.duration = EbbMotion.fadeDuration
            scale.timingFunction = EbbMotion.timingFunction
            layer.transform = target
            layer.add(scale, forKey: "paletteScale")
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = EbbMotion.fadeDuration
            context.timingFunction = EbbMotion.timingFunction
            current.animator().alphaValue = 0
        } completionHandler: { [weak self, weak current] in
            Task { @MainActor in
                guard let self, let current, self.panel === current, self.isClosing else { return }
                self.isClosing = false
                current.close()
            }
        }
    }

    func windowDidResignKey(_ notification: Notification) {
        guard let current = notification.object as? NSWindow, current === panel else { return }
        if store?.commandSearchOwner === current.parent {
            store?.showCommands = false
        }
        dismiss()
    }

    func windowWillClose(_ notification: Notification) {
        guard let current = notification.object as? CommandSearchPanel, current === panel else { return }
        let parent = current.parent
        isClosing = false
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
        isClosing = false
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
