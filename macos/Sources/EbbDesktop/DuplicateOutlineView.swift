import AppKit

final class DuplicateOutlineView: NSOutlineView {
    var keepCurrent: (() -> Void)?
    var copyCurrent: (() -> Void)?
    var contextMenuProvider: ((Int) -> NSMenu?)?

    override func keyDown(with event: NSEvent) {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if event.charactersIgnoringModifiers == " ", modifiers.isEmpty {
            keepCurrent?()
        } else if event.charactersIgnoringModifiers == "c", modifiers == .command {
            copyCurrent?()
        } else { super.keyDown(with: event) }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let row = row(at: convert(event.locationInWindow, from: nil))
        guard row >= 0 else { return nil }
        selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        return contextMenuProvider?(row)
    }
}
