import AppKit
import EbbCore

final class DuplicateCaptionView: NSView {
    let name = NSTextField(labelWithString: "")
    let location = NSTextField(labelWithString: "")
    let size = NSTextField(labelWithString: "")
    let modified = NSTextField(labelWithString: "")
    private(set) var path = ""
    private var sharedFolderLocation: (summary: String, branch: String)?
    private var recoverableSize: (full: String, compact: String)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        name.font = .systemFont(ofSize: 14, weight: .medium)
        name.textColor = .labelColor
        for field in [location, size, modified] {
            field.font = .systemFont(ofSize: 12)
            field.textColor = .secondaryLabelColor
        }
        size.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        for field in [name, location, size, modified] {
            field.lineBreakMode = .byTruncatingMiddle
            field.maximumNumberOfLines = 1
            field.isSelectable = false
            addSubview(field)
        }
        size.alignment = .right
        location.lineBreakMode = .byTruncatingHead
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 58) }

    func configure(copy: DuplicateCopy, root: String?, disposition: DuplicateCopyDisposition, comparedWith: String? = nil, otherDate: Int64? = nil) {
        path = copy.path
        let url = URL(fileURLWithPath: copy.path)
        name.stringValue = url.lastPathComponent
        sharedFolderLocation = comparedWith.flatMap { DiskFormat.comparisonFolder(for: copy.path, comparedWith: $0) }
        location.stringValue = sharedFolderLocation?.summary ?? DiskFormat.parentLocation(copy.path, relativeTo: root)
        location.lineBreakMode = sharedFolderLocation == nil ? .byTruncatingHead : .byTruncatingMiddle
        if disposition.showsSavings {
            let bytes = DiskFormat.bytes(copy.bytes)
            recoverableSize = (bytes + " recoverable", bytes)
        } else {
            recoverableSize = nil
        }
        var timeHint = ""
        if disposition == .keeper, let otherDate, otherDate != copy.mtime,
           DiskFormat.hasFileDate(copy.mtime), DiskFormat.hasFileDate(otherDate) {
            timeHint = copy.mtime > otherDate ? "Newer" : "Older"
        }
        size.stringValue = recoverableSize?.full ?? (disposition == .retained ? disposition.title : timeHint)
        size.textColor = timeHint.isEmpty ? .secondaryLabelColor : EbbTheme.nativeTide
        size.isHidden = size.stringValue.isEmpty
        modified.stringValue = DiskFormat.fileDate(copy.mtime)
        toolTip = copy.path
        name.toolTip = copy.path; location.toolTip = url.deletingLastPathComponent().path
        size.setAccessibilityLabel(disposition.showsSavings ? "Recoverable space" : timeHint.isEmpty ? "Review choice" : "Compared modification time")
        size.toolTip = disposition.showsSavings ? "Estimated space freed when this copy is removed and Trash is emptied." : timeHint.isEmpty ? nil : timeHint + " than the other copy by modification time."
        modified.toolTip = DiskFormat.hasFileDate(copy.mtime)
            ? "Modified: " + DiskFormat.dateWithSeconds(Date(timeIntervalSince1970: Double(copy.mtime)))
            : "Modified: Not recorded"
        location.setAccessibilityHelp(url.deletingLastPathComponent().path)
        modified.setAccessibilityLabel("Modified")
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let width = max(0, bounds.width)
        if let locationText = sharedFolderLocation {
            let fits = location.singleLineWidth(for: locationText.summary) <= width
            let text = fits ? locationText.summary : locationText.branch
            if location.stringValue != text { location.stringValue = text }
        }
        let dateTextWidth = modified.singleLineWidth()
        if let recovery = recoverableSize {
            let fits = dateTextWidth + 6 + size.singleLineWidth(for: recovery.full) <= width
            let value = fits ? recovery.full : recovery.compact
            if size.stringValue != value { size.stringValue = value }
        }
        let sizeTextWidth = size.isHidden ? 0 : size.singleLineWidth()
        let gap = size.isHidden ? 0 : min(12, max(6, width - dateTextWidth - sizeTextWidth))
        let dateWidth = min(dateTextWidth, max(0, (width - gap) / 2))
        let sizeWidth = min(sizeTextWidth, max(0, width - dateWidth - gap))
        name.place(x: 0, baseline: 44, width: width, height: 18)
        location.place(x: 0, baseline: 26, width: width, height: 16)
        modified.place(x: 0, baseline: 6, width: size.isHidden ? width : max(0, width - sizeWidth - gap), height: 16)
        size.place(x: width - sizeWidth, baseline: 6, width: sizeWidth, height: 16)
    }
}
