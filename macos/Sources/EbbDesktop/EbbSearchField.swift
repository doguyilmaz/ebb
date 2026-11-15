import AppKit
import SwiftUI

struct EbbSearchField: NSViewRepresentable {
    let prompt: String
    @Binding var text: String

    func makeCoordinator() -> SearchFieldCoordinator { SearchFieldCoordinator(text: $text) }

    func makeNSView(context: Context) -> NSSearchField {
        Self.makeField(coordinator: context.coordinator)
    }

    static func makeField(coordinator: SearchFieldCoordinator) -> NSSearchField {
        let field = NSSearchField()
        field.controlSize = .regular
        field.font = .systemFont(ofSize: NSFont.systemFontSize)
        field.sendsSearchStringImmediately = true
        field.sendsWholeSearchString = false
        field.delegate = coordinator; field.target = coordinator
        field.action = #selector(SearchFieldCoordinator.searchChanged(_:))
        coordinator.field = field
        return field
    }

    func updateNSView(_ field: NSSearchField, context: Context) {
        guard !context.coordinator.isDetached else { return }
        context.coordinator.text = $text
        field.isEnabled = context.environment.isEnabled
        field.setAccessibilityLabel(prompt)
        field.placeholderString = prompt
        if field.stringValue != text { field.stringValue = text }
    }
    static func dismantleNSView(_ field: NSSearchField, coordinator: SearchFieldCoordinator) { coordinator.detach() }
}
