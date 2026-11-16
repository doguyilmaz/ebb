import AppKit
import EbbCore
import SwiftUI

/// A bounded native caption: long names/locations cannot push the size and
/// date beyond either preview. Full identity remains available to accessibility
/// and in the tooltip; the shorter location is presentation only.
struct DuplicatePreviewCaption: NSViewRepresentable {
    let copy: DuplicateCopy
    let root: String?

    func makeNSView(context: Context) -> DuplicateCaptionView { DuplicateCaptionView() }
    func updateNSView(_ view: DuplicateCaptionView, context: Context) {
        view.configure(copy: copy, root: root)
    }
    @available(macOS 13.0, *)
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: DuplicateCaptionView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 0, height: 38)
    }
}

final class DuplicateCaptionView: NSView {
    let name = NSTextField(labelWithString: "")
    let location = NSTextField(labelWithString: "")
    let size = NSTextField(labelWithString: "")
    let modified = NSTextField(labelWithString: "")
    private(set) var path = ""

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

    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 38) }

    func configure(copy: DuplicateCopy, root: String?) {
        path = copy.path
        let url = URL(fileURLWithPath: copy.path)
        name.stringValue = url.lastPathComponent
        location.stringValue = Self.location(copy.path, relativeTo: root)
        size.stringValue = DiskFormat.bytes(copy.bytes) + " on disk"
        modified.stringValue = DiskFormat.fileDate(copy.mtime)
        toolTip = copy.path
        name.toolTip = copy.path; location.toolTip = url.deletingLastPathComponent().path
        size.toolTip = size.stringValue; modified.toolTip = "Modified: " + modified.stringValue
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
        let information = min(max(Self.textWidth(size), Self.textWidth(modified)), width * 0.45)
        let nameWidth = max(0, width - information - 12)
        name.frame = CGRect(x: 0, y: 20, width: nameWidth, height: 18)
        location.frame = CGRect(x: 0, y: 0, width: nameWidth, height: 18)
        size.frame = CGRect(x: width - information, y: 20, width: information, height: 18)
        modified.frame = CGRect(x: width - information, y: 0, width: information, height: 18)
    }
}
