import AppKit

final class SearchFieldEditor: NSSearchField {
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
