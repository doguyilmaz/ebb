import AppKit
import EbbCore

final class DuplicateCaptionView: NSView {
    let name = NSTextField(labelWithString: "")
    let location = NSTextField(labelWithString: "")
    let size = NSTextField(labelWithString: "")
    let modified = NSTextField(labelWithString: "")
    private(set) var path = ""
    private var sharedFolderLocation: (summary: String, branch: String)?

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

    func configure(copy: DuplicateCopy, root: String?, kept: Bool, comparedWith: String? = nil) {
        path = copy.path
        let url = URL(fileURLWithPath: copy.path)
        name.stringValue = url.lastPathComponent
        sharedFolderLocation = comparedWith.flatMap { Self.sharedFolderLocation(for: copy.path, comparedWith: $0) }
        location.stringValue = sharedFolderLocation?.summary ?? DiskFormat.parentLocation(copy.path, relativeTo: root)
        location.lineBreakMode = sharedFolderLocation == nil ? .byTruncatingHead : .byTruncatingMiddle
        size.stringValue = kept ? "" : DiskFormat.bytes(copy.bytes) + " recoverable"
        size.isHidden = kept
        modified.stringValue = DiskFormat.fileDate(copy.mtime)
        toolTip = copy.path
        name.toolTip = copy.path; location.toolTip = url.deletingLastPathComponent().path
        size.setAccessibilityLabel("Recoverable space")
        size.toolTip = kept ? nil : "Estimated space freed when this copy is removed and Trash is emptied."
        modified.toolTip = "Modified: " + modified.stringValue
        location.setAccessibilityHelp(url.deletingLastPathComponent().path)
        modified.setAccessibilityLabel("Modified")
        needsLayout = true
    }

    static func textWidth(_ field: NSTextField, text: String? = nil) -> CGFloat {
        // A truncating NSTextField's intrinsic width can reflect its previous
        // constrained frame. Measure the complete string before placing it.
        ceil(((text ?? field.stringValue) as NSString).size(withAttributes: [.font: field.font ?? NSFont.systemFont(ofSize: 12)]).width) + 6
    }

    override func layout() {
        super.layout()
        let width = max(0, bounds.width)
        if let locationText = sharedFolderLocation {
            let fits = Self.textWidth(location, text: locationText.summary) <= width
            let text = fits ? locationText.summary : locationText.branch
            if location.stringValue != text { location.stringValue = text }
        }
        let dateTextWidth = Self.textWidth(modified)
        let sizeTextWidth = size.isHidden ? 0 : Self.textWidth(size)
        let gap = size.isHidden ? 0 : min(12, max(6, width - dateTextWidth - sizeTextWidth))
        let dateWidth = min(dateTextWidth, max(0, (width - gap) / 2))
        let sizeWidth = min(sizeTextWidth, max(0, width - dateWidth - gap))
        name.place(x: 0, baseline: 44, width: width, height: 18)
        location.place(x: 0, baseline: 26, width: width, height: 16)
        modified.place(x: 0, baseline: 6, width: size.isHidden ? width : max(0, width - sizeWidth - gap), height: 16)
        size.place(x: width - sizeWidth, baseline: 6, width: sizeWidth, height: 16)
    }

    private static func sharedFolderLocation(for path: String, comparedWith otherPath: String) -> (summary: String, branch: String)? {
        let folders = (path as NSString).deletingLastPathComponent.split(separator: "/")
        let otherFolders = (otherPath as NSString).deletingLastPathComponent.split(separator: "/")
        guard folders != otherFolders, let last = folders.last else { return nil }
        var equalTail = 0
        for (folder, other) in zip(folders.reversed(), otherFolders.reversed()) {
            guard folder == other else { break }
            equalTail += 1
        }
        guard equalTail > 0, equalTail < folders.count else { return nil }
        let branch = String(folders[folders.count - equalTail - 1])
        let separator = equalTail == 1 ? " › " : " › … › "
        return (branch + separator + String(last), branch)
    }
}
