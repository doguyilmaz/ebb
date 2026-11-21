import AppKit

final class NativeFileValueCell: NSTableCellView {
    let value = NSTextField(labelWithString: "")
    private(set) var share: NSTextField?
    var leadingInset: CGFloat = 4 { didSet { needsLayout = true } }
    var trailingInset: CGFloat = 4 { didSet { needsLayout = true } }
    override init(frame: NSRect) {
        super.init(frame: frame)
        value.lineBreakMode = .byTruncatingTail
        addSubview(value)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func setSizeShare(_ fraction: Double?) {
        guard let fraction else {
            guard let share else { return }
            share.isHidden = true
            share.stringValue = ""
            share.setAccessibilityLabel(nil)
            toolTip = nil
            needsLayout = true
            return
        }
        let label = share ?? makeShareLabel()
        let percentage = fraction.formatted(.percent.precision(.fractionLength(0...1)))
        let explanation = "\(percentage) of listed allocated space"
        label.stringValue = percentage
        label.setAccessibilityLabel(explanation)
        label.isHidden = false
        toolTip = explanation
        needsLayout = true
    }

    private func makeShareLabel() -> NSTextField {
        let label = NSTextField(labelWithString: "")
        label.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        label.textColor = .secondaryLabelColor
        label.alignment = .right
        label.lineBreakMode = .byTruncatingTail
        addSubview(label)
        share = label
        return label
    }

    override func layout() {
        super.layout()
        let width = max(0, bounds.width - leadingInset - trailingInset)
        let center = floor(bounds.midY)
        value.place(x: leadingInset, baseline: share?.isHidden == false ? center + 8 : center - 4, width: width, height: 20)
        share?.place(x: leadingInset, baseline: center - 14, width: width, height: 18)
    }
}
