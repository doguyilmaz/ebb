import AppKit
import SwiftUI

final class WorkspaceWindowNSView: NSView {
    var store: EbbStore?
    private var scanAccessory: NSTitlebarAccessoryViewController?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else { return }
        // Resizing from this callback re-enters the layout that attaches the anchor.
        // SwiftUI owns the window's initial placement and restoration.
        store?.workspaceWindow = window
        if scanAccessory == nil, let store {
            let accessory = NSTitlebarAccessoryViewController()
            accessory.layoutAttribute = .left
            accessory.view = NSHostingView(rootView: WorkspaceContextBar(store: store))
            accessory.view.setFrameSize(NSSize(width: 410, height: 52))
            window.addTitlebarAccessoryViewController(accessory)
            scanAccessory = accessory
        }
    }
}
