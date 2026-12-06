import AppKit
import SwiftUI

@MainActor
final class PreferencePatternEditorCoordinator: NSObject, NSTextViewDelegate {
    var text: Binding<String>
    weak var editor: NSTextView?
    private(set) var detached = false
    init(text: Binding<String>) { self.text = text }
    func textDidChange(_ notification: Notification) {
        guard !detached, let sender = notification.object as? NSTextView,
              sender === editor, sender.isEditable, text.wrappedValue != sender.string else { return }
        text.wrappedValue = sender.string
    }
    func detach() {
        detached = true
        editor?.delegate = nil
        editor = nil
        text = .constant("")
    }
}
