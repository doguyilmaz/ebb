import AppKit

final class SystemActivityProcessTableView: NSTableView, NSMenuItemValidation {
    var processMenu: ((Int) -> NSMenu?)?
    var copyReadings: (() -> Void)?
    var canCopyReadings: (() -> Bool)?
    @objc func copy(_ sender: Any?) { if canCopyReadings?() == true { copyReadings?() } }
    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        menuItem.action == #selector(copy(_:)) ? canCopyReadings?() == true : true
    }
    override func menu(for event: NSEvent) -> NSMenu? {
        let index = row(at: convert(event.locationInWindow, from: nil))
        return index >= 0 ? processMenu?(index) : nil
    }
    override func keyDown(with event: NSEvent) {
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        if modifiers == .command, event.charactersIgnoringModifiers?.lowercased() == "c" { copy(nil) }
        else { super.keyDown(with: event) }
    }
}
