import AppKit
import QuartzCore

final class DiskMapLayer: CAShapeLayer {
    private(set) var nameText: CATextLayer?
    private(set) var sizeText: CATextLayer?

    override init() { super.init() }
    override init(layer: Any) {
        nameText = (layer as? DiskMapLayer)?.nameText
        sizeText = (layer as? DiskMapLayer)?.sizeText
        super.init(layer: layer)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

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
