import AppKit

final class WorkspaceWindowNSView: NSView {
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window, !UserDefaults.standard.bool(forKey: "workspace.readableSizeApplied") else { return }
        let available = window.screen?.visibleFrame.size ?? CGSize(width: 1440, height: 960)
        window.setContentSize(CGSize(width: min(1380, available.width - 40), height: min(900, available.height - 60)))
        window.center()
        UserDefaults.standard.set(true, forKey: "workspace.readableSizeApplied")
    }
}
