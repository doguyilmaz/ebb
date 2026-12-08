import AppKit

@MainActor
final class PaletteSearchInputCoordinator: NSObject, NSSearchFieldDelegate {
    var input: PaletteSearchInput
    init(input: PaletteSearchInput) { self.input = input }
    func controlTextDidChange(_ notification: Notification) {
        guard let field = notification.object as? NSSearchField else { return }
        input.text = field.stringValue
    }
    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.moveDown(_:)): input.move(1)
        case #selector(NSResponder.moveUp(_:)): input.move(-1)
        case #selector(NSResponder.insertNewline(_:)): input.submit()
        case #selector(NSResponder.cancelOperation(_:)): input.cancel()
        default: return false
        }
        return true
    }
}
