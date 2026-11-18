import AppKit
import SwiftUI

struct EbbSearchField: NSViewRepresentable {
    enum Appearance { case system, browse }

    let prompt: String
    @Binding var text: String
    var appearance: Appearance = .system

    func makeCoordinator() -> SearchFieldCoordinator { SearchFieldCoordinator(text: $text) }

    func makeNSView(context: Context) -> NSView {
        let field = Self.makeField(coordinator: context.coordinator, appearance: appearance)
        return appearance == .browse ? BrowseSearchControl(field: field) : field
    }

    static func makeField(coordinator: SearchFieldCoordinator, appearance: Appearance = .system) -> NSSearchField {
        let field = appearance == .browse ? BrowseSearchEditor() : NSSearchField()
        field.controlSize = .regular
        field.font = .systemFont(ofSize: NSFont.systemFontSize)
        field.sendsSearchStringImmediately = true
        field.sendsWholeSearchString = false
        field.delegate = coordinator; field.target = coordinator
        field.action = #selector(SearchFieldCoordinator.searchChanged(_:))
        coordinator.field = field
        return field
    }

    func updateNSView(_: NSView, context: Context) {
        guard !context.coordinator.isDetached, let field = context.coordinator.field else { return }
        context.coordinator.text = $text
        field.isEnabled = context.environment.isEnabled
        field.setAccessibilityLabel(prompt)
        if appearance == .browse {
            if field.placeholderAttributedString?.string != prompt {
                field.placeholderAttributedString = NSAttributedString(string: prompt,
                    attributes: [.foregroundColor: NSColor.secondaryLabelColor])
            }
        } else {
            field.placeholderString = prompt
        }
        if field.stringValue != text { field.stringValue = text }
    }
    static func dismantleNSView(_: NSView, coordinator: SearchFieldCoordinator) { coordinator.detach() }
}
