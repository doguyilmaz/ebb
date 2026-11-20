import AppKit
import SwiftUI

final class WorkspaceWindowNSView: NSView {
    var store: EbbStore?
    private var scanAccessory: NSTitlebarAccessoryViewController?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else { return }
        store?.workspaceWindow = window
        if scanAccessory == nil, let store {
            let accessory = NSTitlebarAccessoryViewController()
            accessory.layoutAttribute = .left
            accessory.view = NSHostingView(rootView: WorkspaceContextBar(store: store))
            accessory.view.setFrameSize(NSSize(width: 410, height: 52))
            window.addTitlebarAccessoryViewController(accessory)
            scanAccessory = accessory
        }
        guard !UserDefaults.standard.bool(forKey: "workspace.readableSizeApplied") else { return }
        let available = window.screen?.visibleFrame.size ?? CGSize(width: 1440, height: 960)
        window.setContentSize(CGSize(width: min(1380, available.width - 40), height: min(900, available.height - 60)))
        window.center()
        UserDefaults.standard.set(true, forKey: "workspace.readableSizeApplied")
    }
}
