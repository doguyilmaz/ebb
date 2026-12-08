import AppKit

final class PaletteTableView: NSTableView {
    var chooseCurrent: (() -> Void)?
    var cancel: (() -> Void)?
    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 36, 76: chooseCurrent?()
        case 53: cancel?()
        default: super.keyDown(with: event)
        }
    }
}
