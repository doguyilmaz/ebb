import AppKit
import EbbCore

/// Recorded metadata stays beside each copy, including copies not currently
/// previewed. It informs the choice; it never determines which file is kept.
final class DuplicateCopyMetadataCell: NSTableCellView {
    let size = NSTextField(labelWithString: "")
    let modified = DuplicateModifiedDateField(labelWithString: "")
    private var savedAmount: String?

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
        savedAmount = showsSavings ? DiskFormat.bytes(copy.bytes) : nil
        size.isHidden = !showsSavings
        size.toolTip = showsSavings ? "Estimated space freed when this copy is removed and Trash is emptied." : nil
        let status = savedAmount.map { $0 + " recoverable" } ?? disposition.title
        toolTip = "\(status)\nModified: \(modified.recordedTimestamp)\n\(copy.path)"
        updateAmountLabel(availableWidth: max(0, bounds.width - 8))
    }

    override func layout() {
        super.layout()
        let width = max(0, bounds.width - 8)
        updateAmountLabel(availableWidth: width)
        size.place(x: 4, baseline: 40, width: width, height: 20)
        modified.place(x: 4, baseline: 17, width: width, height: 18)
    }

    private func updateAmountLabel(availableWidth: CGFloat) {
        guard let savedAmount else {
            if !size.stringValue.isEmpty { size.stringValue = "" }
            return
        }
        let full = savedAmount + " recoverable"
        let label = availableWidth == 0 || size.singleLineWidth(for: full) <= availableWidth ? full : savedAmount
        if size.stringValue != label { size.stringValue = label }
    }
}
