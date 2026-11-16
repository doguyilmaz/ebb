import AppKit
import EbbCore

/// Recorded metadata stays beside each copy, including copies not currently
/// previewed. It informs the choice; it never determines which file is kept.
final class DuplicateCopyMetadataCell: NSTableCellView {
    let size = NSTextField(labelWithString: "")
    let modified = DuplicateModifiedDateField(labelWithString: "")

    override init(frame: NSRect) {
        super.init(frame: frame)
        size.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        size.textColor = .labelColor
        modified.font = .systemFont(ofSize: 12)
        modified.textColor = .secondaryLabelColor
        for field in [size, modified] {
            field.alignment = .right
            field.lineBreakMode = .byTruncatingTail
            field.maximumNumberOfLines = 1
            addSubview(field)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(_ copy: DuplicateCopy) {
        size.stringValue = DiskFormat.bytes(copy.bytes) + " recoverable"
        modified.stringValue = DiskFormat.fileDate(copy.mtime)
        let timestamp = copy.mtime > 0
            ? Date(timeIntervalSince1970: Double(copy.mtime)).formatted(date: .abbreviated, time: .standard)
            : "Not recorded"
        size.setAccessibilityLabel("Recoverable space")
        modified.setAccessibilityLabel("Modified")
        modified.recordedTimestamp = timestamp
        toolTip = "\(size.stringValue)\nModified: \(timestamp)\n\(copy.path)"
        size.toolTip = size.stringValue + ". Estimated space freed if this copy is removed; shared blocks can reduce it."
        modified.toolTip = "Modified: " + timestamp
    }

    override func layout() {
        super.layout()
        let width = max(0, bounds.width - 8)
        size.frame = CGRect(x: 4, y: 34, width: width, height: 20)
        modified.frame = CGRect(x: 4, y: 11, width: width, height: 18)
    }
}
