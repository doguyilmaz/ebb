import AppKit

final class DuplicateFileNameCell: NSTableCellView {
    let symbol = NSImageView()
    let name = NSTextField(labelWithString: "")
    let location = NSTextField(labelWithString: "")
    private var locationCaption: DistinctFileFolders.Caption?

    override init(frame: NSRect) {
        super.init(frame: frame)
        name.font = .systemFont(ofSize: 15, weight: .medium)
        name.textColor = .labelColor
        name.lineBreakMode = .byTruncatingMiddle
        location.font = .systemFont(ofSize: 13)
        location.textColor = .secondaryLabelColor
        location.lineBreakMode = .byTruncatingMiddle
        symbol.imageScaling = .scaleProportionallyDown
        for view in [symbol, name, location] { addSubview(view) }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configureLocation(_ caption: DistinctFileFolders.Caption?, fallback: @autoclosure () -> String, fullPath: String) {
        locationCaption = caption
        location.stringValue = caption?.title ?? fallback()
        location.lineBreakMode = caption == nil ? .byTruncatingHead : .byTruncatingMiddle
        location.setAccessibilityHelp(fullPath)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let inset: CGFloat = symbol.isHidden ? 8 : 38
        let width = max(0, bounds.width - inset - 12)
        if let caption = locationCaption {
            let fits = location.singleLineWidth(for: caption.title) <= width
            let label = fits ? caption.title : caption.compact ?? caption.title
            if location.stringValue != label { location.stringValue = label }
        }
        symbol.frame = CGRect(x: 7, y: 22, width: 20, height: 20)
        name.place(x: inset, baseline: 40, width: width, height: 20)
        location.place(x: inset, baseline: 17, width: width, height: 18)
    }
}
