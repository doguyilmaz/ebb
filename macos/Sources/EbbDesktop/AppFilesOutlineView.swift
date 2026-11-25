import AppKit

final class AppFilesOutlineView: NSOutlineView {
    var toggleCurrent: (() -> Void)?
    var copyCurrent: (() -> Void)?
    var inspectCurrent: (() -> Void)?
    var contextMenuProvider: ((Int) -> NSMenu?)?

    override func keyDown(with event: NSEvent) {
        if event.charactersIgnoringModifiers == " ", event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty {
            toggleCurrent?()
        } else if event.charactersIgnoringModifiers == "c", event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command {
            copyCurrent?()
        } else { super.keyDown(with: event) }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if window?.firstResponder === self, event.charactersIgnoringModifiers == "i",
           event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command, let inspectCurrent {
            inspectCurrent()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let row = row(at: convert(event.locationInWindow, from: nil))
        guard row >= 0 else { return nil }
        selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        return contextMenuProvider?(row)
    }
}
