import AppKit

final class CleanupNameCell: NSTableCellView {
    var key: String?
    let check = TideBezelButton(checkboxWithTitle: "", target: nil, action: nil)
    let symbol = NSImageView()
    let name = NSTextField(labelWithString: "")
    let detail = NSTextField(labelWithString: "")
    let context = NSTextField(labelWithString: "")
    private var detailWidth: CGFloat = 0
    private var contextWidth: CGFloat = 0

    override init(frame: NSRect) {
        super.init(frame: frame)
        check.controlSize = .small
        check.allowsMixedState = true
        name.lineBreakMode = .byTruncatingMiddle
        detail.lineBreakMode = .byTruncatingTail
        detail.font = .systemFont(ofSize: 13, weight: .medium)
        context.lineBreakMode = .byTruncatingTail
        context.font = .systemFont(ofSize: 12)
        context.textColor = .secondaryLabelColor
        context.isHidden = true
        symbol.imageScaling = .scaleProportionallyDown
        for view in [check, symbol, name, detail, context] { addSubview(view) }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func updateSubtitle(_ subtitle: CleanupOutlineNode.Subtitle) {
        if detail.stringValue != subtitle.action {
            detail.stringValue = subtitle.action
            detailWidth = detail.singleLineWidth()
        }
        let secondary = subtitle.context ?? ""
        if context.stringValue != secondary {
            context.stringValue = secondary
            contextWidth = secondary.isEmpty ? 0 : context.singleLineWidth()
        }
        context.isHidden = secondary.isEmpty
        detail.textColor = subtitle.warns ? EbbTheme.nativeWarning : .secondaryLabelColor
        needsLayout = true
    }

    override func layout() {
        super.layout()
        check.frame = NSRect(x: 1, y: (bounds.height - 18) / 2, width: 18, height: 18)
        symbol.frame = NSRect(x: 28, y: (bounds.height - 18) / 2, width: 18, height: 18)
        let inset: CGFloat = symbol.isHidden ? 49 : 55
        let width = max(0, bounds.width - inset - 4)
        let detailBaseline = bounds.maxY - 35
        name.place(x: inset, baseline: bounds.maxY - 17, width: width, height: 20)
        detail.place(x: inset, baseline: detailBaseline, width: min(width, detailWidth), height: 18)
        if !context.isHidden {
            let spacing: CGFloat = 7
            if detailWidth + spacing + contextWidth <= width {
                context.place(x: inset + detailWidth + spacing, baseline: detailBaseline, width: contextWidth, height: 16)
            } else {
                context.place(x: inset, baseline: detailBaseline - 17, width: width, height: 16)
            }
        }
    }
}
