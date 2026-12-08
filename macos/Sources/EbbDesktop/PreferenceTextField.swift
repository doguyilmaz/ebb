import AppKit
import SwiftUI

struct PreferenceTextField: NSViewRepresentable {
    enum Style { case compact, shortNumber, largeNumber }

    let placeholder: String
    @Binding var text: String
    let label: String
    var hint: String? = nil
    let style: Style
    @Environment(\.isEnabled) private var isEnabled

    init(_ placeholder: String, text: Binding<String>, label: String, hint: String? = nil, style: Style = .compact) {
        self.placeholder = placeholder
        _text = text
        self.label = label
        self.hint = hint
        self.style = style
    }

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    func makeNSView(context: Context) -> Host {
        let host = Host(style: style)
        host.field.delegate = context.coordinator
        return host
    }

    func updateNSView(_ host: Host, context: Context) {
        context.coordinator.text = $text
        let field = host.field
        field.placeholderString = placeholder
        field.setAccessibilityLabel(label)
        field.setAccessibilityHelp(hint)
        if field.isEnabled != isEnabled {
            field.isEnabled = isEnabled
            host.needsDisplay = true
        }
        if let editor = field.currentEditor() {
            if editor.string != text { editor.string = text }
        } else if field.stringValue != text {
            field.stringValue = text
        }
    }

    final class Host: NativeInputSurface {
        private let preferredSize: NSSize
        private let surfaceHeight: CGFloat

        init(style: Style) {
            let large = style == .largeNumber
            let width: CGFloat = large ? 92 : style == .shortNumber ? 58 : 90
            surfaceHeight = large ? 34 : 28
            preferredSize = NSSize(width: width, height: surfaceHeight)
            super.init(field: Field(string: ""))
            field.isEditable = true
            field.isSelectable = true
            field.controlSize = large ? .large : .regular
            field.font = large ? .systemFont(ofSize: 22, weight: .medium) : .systemFont(ofSize: 14)
            field.cell?.usesSingleLineMode = true
            field.cell?.isScrollable = true
            frame.size = preferredSize
            placeField()
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("Use init(frame:)") }

        override var intrinsicContentSize: NSSize { preferredSize }
        override var outlineBounds: NSRect { bounds.insetBy(dx: 0, dy: (bounds.height - surfaceHeight) / 2) }

        override func layout() {
            super.layout()
            placeField()
        }

        private func placeField() {
            let textHeight = field.cell?.cellSize.height ?? surfaceHeight
            let verticalInset = max(0, (surfaceHeight - textHeight) / 2)
            field.frame = outlineBounds.insetBy(dx: 4, dy: verticalInset)
        }
    }

    private final class Field: NSTextField {
        override func becomeFirstResponder() -> Bool {
            let accepted = super.becomeFirstResponder()
            if accepted { superview?.needsDisplay = true }
            return accepted
        }

        override func textDidEndEditing(_ notification: Notification) {
            super.textDidEndEditing(notification)
            superview?.needsDisplay = true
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
