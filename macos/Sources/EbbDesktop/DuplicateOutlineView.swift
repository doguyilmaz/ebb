import AppKit

final class DuplicateOutlineView: NSOutlineView {
    var keepCurrent: (() -> Void)?
    var copyCurrent: (() -> Void)?
    var compareCurrent: (() -> Bool)?
    var contextMenuProvider: ((Int) -> NSMenu?)?

    override func keyDown(with event: NSEvent) {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let characters = event.charactersIgnoringModifiers
        if characters == " ", modifiers.isEmpty {
            keepCurrent?()
        } else if characters == "c", modifiers == .command {
            copyCurrent?()
        } else if characters == "\r" || characters == "\u{3}", modifiers.isEmpty, compareCurrent?() == true {
            return
        } else { super.keyDown(with: event) }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let row = row(at: convert(event.locationInWindow, from: nil))
        guard row >= 0 else { return nil }
        selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        return contextMenuProvider?(row)
    }
}
