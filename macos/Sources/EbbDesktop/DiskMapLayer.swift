import AppKit
import QuartzCore

final class DiskMapLayer: CAShapeLayer {
    let nameText: CATextLayer
    let sizeText: CATextLayer

    override init() {
        nameText = CATextLayer()
        sizeText = CATextLayer()
        super.init()
        nameText.truncationMode = .end
        sizeText.truncationMode = .end
        addSublayer(nameText)
        addSublayer(sizeText)
    }
    override init(layer: Any) {
        nameText = (layer as? DiskMapLayer)?.nameText ?? CATextLayer()
        sizeText = (layer as? DiskMapLayer)?.sizeText ?? CATextLayer()
        super.init(layer: layer)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}
