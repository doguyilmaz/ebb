import AppKit

final class NativeFileValueCell: NSTableCellView {
    private static let percentStyle = FloatingPointFormatStyle<Double>.Percent.percent.precision(.fractionLength(0...1))
    let value = NSTextField(labelWithString: "")
    private(set) var share: NSTextField?
    var leadingInset: CGFloat = 4 { didSet { if oldValue != leadingInset { needsLayout = true } } }
    var trailingInset = NativeFileColumnLayout.numericTrailing { didSet { if oldValue != trailingInset { needsLayout = true } } }
    var reservesSecondaryLine = false { didSet { if oldValue != reservesSecondaryLine { needsLayout = true } } }
    override init(frame: NSRect) {
        super.init(frame: frame)
        value.lineBreakMode = .byTruncatingTail
        addSubview(value)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func setSizeShare(_ fraction: Double?) {
        guard let fraction else {
            guard let share, !share.isHidden else { return }
            share.isHidden = true
            share.stringValue = ""
            share.setAccessibilityLabel(nil)
            toolTip = nil
            needsLayout = true
            return
        }
        let wasHidden = share?.isHidden ?? true
        let label = share ?? makeShareLabel()
        let percentage = fraction.formatted(Self.percentStyle)
        if wasHidden || label.stringValue != percentage {
            let explanation = "\(percentage) of listed allocated space"
            label.stringValue = percentage
            label.setAccessibilityLabel(explanation)
            toolTip = explanation
        }
        if wasHidden {
            label.isHidden = false
            needsLayout = true
        }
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
        let offset = reservesSecondaryLine || share?.isHidden == false ? NativeFileColumnLayout.primaryBaselineOffset
            : NativeFileColumnLayout.singleLineBaselineOffset
        value.place(x: leadingInset, baseline: center + offset, width: width, height: 20)
        share?.place(x: leadingInset, baseline: center - 14, width: width, height: 18)
    }
}
