import AppKit

final class CommandSearchButton: NSButton {
    var windowReady: (() -> Void)?
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil { windowReady?() }
    }
}
