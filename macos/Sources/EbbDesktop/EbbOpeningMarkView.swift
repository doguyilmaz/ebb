import AppKit
import QuartzCore

final class EbbOpeningMarkView: NSView {
    private let inner = CALayer()
    private let outer = CALayer()
    private let center = CALayer()
    var animating = false { didSet { updateMotion() } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        for (layer, part) in [(inner, EbbBrandPart.innerBand), (outer, .outerBand), (center, .crescent)] {
            let image = EbbBrandMark.artwork(size: 384, part: part)
            layer.contents = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
            layer.contentsGravity = .resizeAspect
            self.layer?.addSublayer(layer)
        }
        setAccessibilityElement(false)
    }
    required init?(coder: NSCoder) { nil }

    override func layout() {
        super.layout()
        CATransaction.begin(); CATransaction.setDisableActions(true)
        let side = min(bounds.width, bounds.height)
        let rect = CGRect(x: bounds.midX - side / 2, y: bounds.midY - side / 2, width: side, height: side)
        inner.frame = rect; outer.frame = rect
        // The crescent source is 232 units inside the complete 624-unit mark.
        center.bounds = CGRect(x: 0, y: 0, width: side * 232 / 624, height: side * 232 / 624)
        center.position = CGPoint(x: bounds.midX, y: bounds.midY)
        CATransaction.commit()
    }

    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); updateMotion() }
    override func viewDidHide() { super.viewDidHide(); stop() }
    override func viewDidUnhide() { super.viewDidUnhide(); updateMotion() }

    func stop() { inner.removeAllAnimations(); outer.removeAllAnimations() }

    private func updateMotion() {
        guard animating, window != nil, !isHiddenOrHasHiddenAncestor else { stop(); return }
        for (layer, duration, direction) in [(inner, 16.0, 1.0), (outer, 24.0, -1.0)] {
            guard layer.animation(forKey: "ebb.orbit") == nil else { continue }
            let motion = CABasicAnimation(keyPath: "transform.rotation.z")
            motion.fromValue = 0; motion.toValue = direction * 2 * Double.pi
            motion.duration = duration; motion.repeatCount = .infinity
            motion.timingFunction = CAMediaTimingFunction(name: .linear)
            layer.add(motion, forKey: "ebb.orbit")
        }
    }
}
