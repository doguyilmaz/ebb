import AppKit
import SwiftUI

struct PreferenceCompactTextField: NSViewRepresentable {
    let placeholder: String
    @Binding var text: String
    let label: String
    var hint: String? = nil
    @Environment(\.isEnabled) private var isEnabled

    init(_ placeholder: String, text: Binding<String>, label: String, hint: String? = nil) {
        self.placeholder = placeholder
        _text = text
        self.label = label
        self.hint = hint
    }

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    func makeNSView(context: Context) -> Host {
        let host = Host(frame: CGRect(x: 0, y: 0, width: 90, height: 28))
        host.field.delegate = context.coordinator
        return host
    }

    func updateNSView(_ host: Host, context: Context) {
        context.coordinator.text = $text
        let field = host.field
        field.placeholderString = placeholder
        field.setAccessibilityLabel(label)
        field.setAccessibilityHelp(hint)
        field.isEnabled = isEnabled
        if let editor = field.currentEditor() {
            if editor.string != text { editor.string = text }
        } else if field.stringValue != text {
            field.stringValue = text
        }
    }

    final class Host: NSView {
        let field = NSTextField(string: "")

        override init(frame: NSRect) {
            super.init(frame: frame)
            field.isBezeled = true
            field.bezelStyle = .roundedBezel
            field.isEditable = true
            field.isSelectable = true
            field.controlSize = .regular
            field.font = .systemFont(ofSize: 14)
            field.cell?.usesSingleLineMode = true
            addSubview(field)
            placeField()
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("Use init(frame:)") }

        override var intrinsicContentSize: NSSize { NSSize(width: 90, height: 28) }

        override func layout() {
            super.layout()
            placeField()
        }

        private func placeField() {
            let fieldHeight: CGFloat = 25
            field.frame = CGRect(x: bounds.minX, y: bounds.midY - fieldHeight / 2, width: bounds.width, height: fieldHeight)
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var text: Binding<String>

        init(text: Binding<String>) { self.text = text }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField, field.isEnabled else { return }
            text.wrappedValue = field.currentEditor()?.string ?? field.stringValue
        }
    }
}
