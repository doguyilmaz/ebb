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

    func configure(_ copy: DuplicateCopy, disposition: DuplicateCopyDisposition) {
        modified.stringValue = DiskFormat.fileDate(copy.mtime)
        let timestamp = copy.mtime > 0
            ? Date(timeIntervalSince1970: Double(copy.mtime)).formatted(date: .abbreviated, time: .standard)
            : "Not recorded"
        size.setAccessibilityLabel("Recoverable space")
        modified.setAccessibilityLabel("Modified")
        modified.recordedTimestamp = timestamp
        modified.toolTip = "Modified: " + timestamp
        updateSavings(for: copy, disposition: disposition)
    }

    func updateSavings(for copy: DuplicateCopy, disposition: DuplicateCopyDisposition) {
        let showsSavings = disposition.showsSavings
        size.stringValue = showsSavings ? DiskFormat.bytes(copy.bytes) + " recoverable" : ""
        size.isHidden = !showsSavings
        size.toolTip = showsSavings ? "Estimated space freed when this copy is removed and Trash is emptied." : nil
        let status = showsSavings ? size.stringValue : disposition.title
        toolTip = "\(status)\nModified: \(modified.recordedTimestamp)\n\(copy.path)"
    }

    override func layout() {
        super.layout()
        let width = max(0, bounds.width - 8)
        size.place(x: 4, baseline: 40, width: width, height: 20)
        modified.place(x: 4, baseline: 17, width: width, height: 18)
    }
}
