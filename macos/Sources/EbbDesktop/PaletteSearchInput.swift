import AppKit
import SwiftUI

struct PaletteSearchInput: NSViewRepresentable {
    @Binding var text: String
    let submit: () -> Void
    let move: (Int) -> Void
    let cancel: () -> Void

    func makeCoordinator() -> PaletteSearchInputCoordinator { PaletteSearchInputCoordinator(input: self) }
    func makeNSView(context: Context) -> PaletteSearchField {
        let field = PaletteSearchField()
        field.font = .systemFont(ofSize: 16)
        field.placeholderString = "Search tasks and files"
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        (field.cell as? NSSearchFieldCell)?.searchButtonCell = nil
        field.sendsSearchStringImmediately = true
        field.sendsWholeSearchString = false
        field.delegate = context.coordinator
        field.setAccessibilityLabel("Search tasks and files")
        return field
    }
    func updateNSView(_ field: PaletteSearchField, context: Context) {
        context.coordinator.input = self
        if field.stringValue != text { field.stringValue = text }
    }
}
