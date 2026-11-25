import AppKit
import EbbCore

final class DuplicateCaptionView: NSView {
    let name = NSTextField(labelWithString: "")
    let location = NSTextField(labelWithString: "")
    let size = NSTextField(labelWithString: "")
    let modified = NSTextField(labelWithString: "")
    private(set) var path = ""
    private var stacked = false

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
        size.alignment = .right; modified.alignment = .right
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: stacked ? 58 : 38) }

    func configure(copy: DuplicateCopy, root: String?, kept: Bool, stacked: Bool) {
        if self.stacked != stacked {
            self.stacked = stacked
            invalidateIntrinsicContentSize()
        }
        path = copy.path
        let url = URL(fileURLWithPath: copy.path)
        name.stringValue = url.lastPathComponent
        location.stringValue = Self.location(copy.path, relativeTo: root)
        location.lineBreakMode = stacked ? .byTruncatingHead : .byTruncatingMiddle
        size.stringValue = kept ? "" : DiskFormat.bytes(copy.bytes) + " recoverable"
        size.isHidden = kept
        modified.stringValue = DiskFormat.fileDate(copy.mtime)
        modified.alignment = stacked ? .left : .right
        toolTip = copy.path
        name.toolTip = copy.path; location.toolTip = url.deletingLastPathComponent().path
        size.setAccessibilityLabel("Recoverable space")
        size.toolTip = kept ? nil : "Estimated space freed when this copy is removed and Trash is emptied."
        modified.toolTip = "Modified: " + modified.stringValue
        location.setAccessibilityHelp(url.deletingLastPathComponent().path)
        modified.setAccessibilityLabel("Modified")
        needsLayout = true
    }

    static func location(_ path: String, relativeTo root: String?) -> String {
        let parent = (path as NSString).deletingLastPathComponent
        guard let root, root.hasPrefix("/"), !root.isEmpty else { return parent }
        var normalizedRoot = root
        while normalizedRoot.count > 1 && normalizedRoot.hasSuffix("/") { normalizedRoot.removeLast() }
        if parent == normalizedRoot { return (parent as NSString).lastPathComponent.isEmpty ? "/" : (parent as NSString).lastPathComponent }
        let prefix = normalizedRoot == "/" ? "/" : normalizedRoot + "/"
        guard parent.hasPrefix(prefix) else { return parent }
        return String(parent.dropFirst(prefix.count)).replacingOccurrences(of: "/", with: " › ")
    }

    static func textWidth(_ field: NSTextField) -> CGFloat {
        // A truncating NSTextField's intrinsic width can reflect its previous
        // constrained frame. Measure the complete string before placing it.
        ceil((field.stringValue as NSString).size(withAttributes: [.font: field.font ?? NSFont.systemFont(ofSize: 12)]).width) + 6
    }

    override func layout() {
        super.layout()
        let width = max(0, bounds.width)
        if stacked {
            let dateTextWidth = Self.textWidth(modified)
            let sizeTextWidth = size.isHidden ? 0 : Self.textWidth(size)
            let gap = size.isHidden ? 0 : min(12, max(6, width - dateTextWidth - sizeTextWidth))
            let dateWidth = min(dateTextWidth, max(0, (width - gap) / 2))
            let sizeWidth = min(sizeTextWidth, max(0, width - dateWidth - gap))
            name.place(x: 0, baseline: 44, width: width, height: 18)
            location.place(x: 0, baseline: 26, width: width, height: 16)
            modified.place(x: 0, baseline: 6, width: size.isHidden ? width : max(0, width - sizeWidth - gap), height: 16)
            size.place(x: width - sizeWidth, baseline: 6, width: sizeWidth, height: 16)
            return
        }
        let information = min(max(Self.textWidth(size), Self.textWidth(modified)), width * 0.45)
        let nameWidth = max(0, width - information - 12)
        name.place(x: 0, baseline: 24, width: nameWidth, height: 18)
        location.place(x: 0, baseline: 6, width: nameWidth, height: 16)
        size.place(x: width - information, baseline: 24, width: information, height: 18)
        modified.place(x: width - information, baseline: 6, width: information, height: 16)
    }
}
