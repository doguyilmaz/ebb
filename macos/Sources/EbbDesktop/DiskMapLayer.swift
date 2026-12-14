import AppKit
import QuartzCore

final class DiskMapLayer: CAShapeLayer {
    private(set) var nameText: CATextLayer?
    private(set) var sizeText: CATextLayer?
    var mapDetail: CALayer? {
        didSet {
            oldValue?.removeFromSuperlayer()
            if let mapDetail { insertSublayer(mapDetail, at: 0) }
        }
    }
    private var idleOutline: CGColor?
    private var focusOutline: CGColor?

    override init() { super.init() }
    override init(layer: Any) {
        if let layer = layer as? DiskMapLayer {
            nameText = layer.nameText
            sizeText = layer.sizeText
            idleOutline = layer.idleOutline
            focusOutline = layer.focusOutline
        }
        super.init(layer: layer)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configureOutline(idle: CGColor, focus: CGColor?, focused: Bool) {
        idleOutline = idle
        focusOutline = focus
        setOutlineFocused(focused)
    }

    func setOutlineFocused(_ focused: Bool) {
        lineWidth = focused ? 2 : 0.6
        strokeColor = focused ? focusOutline : idleOutline
    }

    func showNameText() -> CATextLayer {
        let text = showText(nameText)
        nameText = text
        return text
    }

    func showSizeText() -> CATextLayer {
        let text = showText(sizeText)
        sizeText = text
        return text
    }

    private func showText(_ existing: CATextLayer?) -> CATextLayer {
        if let existing {
            if existing.isHidden { existing.isHidden = false }
            return existing
        }
        let text = CATextLayer()
        text.truncationMode = .end
        addSublayer(text)
        return text
    }
}
