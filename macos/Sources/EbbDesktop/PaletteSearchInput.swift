import AppKit
import SwiftUI

struct PaletteSearchInput: NSViewRepresentable {
    @Binding var text: String
    let submit: () -> Void
    let move: (Int) -> Void
    let cancel: () -> Void
    var placeholder = "Search tasks and files"

    var accessibilityName = "Search tasks and files"

    func makeCoordinator() -> PaletteSearchInputCoordinator { PaletteSearchInputCoordinator(input: self) }
    func makeNSView(context: Context) -> PaletteSearchField {
        let field = PaletteSearchField()
        field.stringValue = text
        field.font = .systemFont(ofSize: 16)
        field.placeholderString = placeholder
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        (field.cell as? NSSearchFieldCell)?.searchButtonCell = nil
        field.sendsSearchStringImmediately = true
        field.sendsWholeSearchString = false
        field.delegate = context.coordinator
        field.setAccessibilityLabel(accessibilityName)
        return field
    }
    func updateNSView(_ field: PaletteSearchField, context: Context) {
        context.coordinator.input = self
        field.placeholderString = placeholder
        if !field.stringValue.utf8.elementsEqual(text.utf8) { field.stringValue = text }
    }
}
