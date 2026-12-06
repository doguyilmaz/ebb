import AppKit

/// A compact day label with the complete recorded timestamp for VoiceOver.
/// NSTextField derives accessibilityValue from stringValue, so setting the
/// generic accessibility attribute does not override its abbreviated text.
final class DuplicateModifiedDateField: NSTextField {
    var recordedTimestamp = "Not recorded"

    override func accessibilityValue() -> String? { recordedTimestamp }
}
