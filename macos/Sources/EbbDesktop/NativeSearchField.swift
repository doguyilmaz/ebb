import AppKit
import SwiftUI

struct NativeSearchField: NSViewRepresentable {
    let prompt: String
    @Binding var text: String

    func makeCoordinator() -> SearchFieldCoordinator { SearchFieldCoordinator(text: $text) }

    func makeNSView(context: Context) -> SearchFieldControl {
        SearchFieldControl(field: Self.makeField(coordinator: context.coordinator))
    }

    static func makeField(coordinator: SearchFieldCoordinator) -> NSSearchField {
        let field = SearchFieldEditor()
        field.controlSize = .regular
        field.font = .systemFont(ofSize: NSFont.systemFontSize)
        field.sendsSearchStringImmediately = true
        field.sendsWholeSearchString = false
        field.delegate = coordinator
        field.target = coordinator
        field.action = #selector(SearchFieldCoordinator.searchChanged(_:))
        coordinator.field = field
        return field
    }

    func updateNSView(_ control: SearchFieldControl, context: Context) {
        guard !context.coordinator.isDetached, let field = context.coordinator.field else { return }
        context.coordinator.text = $text
        if field.isEnabled != context.environment.isEnabled {
            field.isEnabled = context.environment.isEnabled
            control.needsDisplay = true
        }
        field.setAccessibilityLabel(prompt)
        if field.placeholderAttributedString?.string != prompt {
            field.placeholderAttributedString = NSAttributedString(string: prompt,
                attributes: [.foregroundColor: NSColor.secondaryLabelColor])
        }
        if !field.stringValue.utf8.elementsEqual(text.utf8) { field.stringValue = text }
    }
    static func dismantleNSView(_: SearchFieldControl, coordinator: SearchFieldCoordinator) { coordinator.detach() }
}
