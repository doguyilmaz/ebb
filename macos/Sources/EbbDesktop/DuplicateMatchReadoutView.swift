import AppKit

final class DuplicateMatchReadoutView: NSView {
    static let width: CGFloat = 136
    static let height: CGFloat = 28
    let fileSize = NSTextField(labelWithString: "")
    let estimate = NSTextField(labelWithString: "")
    private var fullEstimate: String?

    override init(frame: NSRect) {
        super.init(frame: frame)
        fileSize.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        fileSize.textColor = .secondaryLabelColor
        estimate.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        estimate.textColor = .labelColor
        for label in [fileSize, estimate] {
            label.alignment = .right
            label.maximumNumberOfLines = 1
            label.lineBreakMode = .byTruncatingTail
            addSubview(label)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(size: String, amount: String?, zeroSavings: Bool) {
        if fileSize.stringValue != size { fileSize.stringValue = size }
        let value = amount.map { zeroSavings ? "No estimated savings" : "Est. \($0) savings" }
        if fullEstimate != value {
            fullEstimate = value
            if let value, let amount, estimate.singleLineWidth(for: value) > Self.width {
                let compact = "≈ \(amount) savings"
                estimate.stringValue = estimate.singleLineWidth(for: compact) <= Self.width ? compact : "≈ \(amount)"
            } else {
                estimate.stringValue = value ?? ""
            }
            estimate.setAccessibilityLabel(value)
        }
        estimate.isHidden = value == nil
        toolTip = value.map { size + " · " + $0 + ". Files in Trash still use space." } ?? size
    }

    override func layout() {
        super.layout()
        let lineHeight = bounds.height / 2
        fileSize.frame = CGRect(x: 0, y: lineHeight, width: bounds.width, height: lineHeight)
        estimate.frame = CGRect(x: 0, y: 0, width: bounds.width, height: lineHeight)
    }
}
