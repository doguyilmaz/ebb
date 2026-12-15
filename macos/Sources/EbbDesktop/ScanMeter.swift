import AppKit
import EbbCore
import SwiftUI

/// The estimate describes enumeration, not the time remaining to analyze or save a scan.
struct ScanMeter: NSViewRepresentable {
    let progress: EbbCore.Progress?
    var stopping = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static func fraction(_ progress: EbbCore.Progress?) -> Double? {
        guard let progress else { return nil }
        if progress.phase == "analyzing" { return 1 }
        guard progress.phase != "checking-changes", let total = progress.estimatedItems, total > 0 else { return nil }
        let counted = Double(progress.files) + Double(progress.dirs)
        guard counted > 0 else { return nil }
        let ratio = counted / Double(total)
        // New files and hard links can take the walk past the estimate.
        // Leave room for them without ever marking a running walk complete.
        let extra = ratio - 0.8
        guard extra > 0 else { return ratio }
        return 0.8 + 0.19 * extra / (extra + 0.19)
    }

    func makeNSView(context: Context) -> ScanMeterView { ScanMeterView(frame: .zero) }

    func updateNSView(_ view: ScanMeterView, context: Context) {
        view.update(fraction: Self.fraction(progress), moving: !reduceMotion && !stopping)
    }

    static func dismantleNSView(_ view: ScanMeterView, coordinator: ()) { view.stop() }
}

/// Core Animation moves the highlights without waking SwiftUI on every frame.
final class ScanMeterView: NSView {
    private let fill = CALayer()
    private let highlights = CAShapeLayer()
    private var fraction: Double?
    private var moving = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
        fill.anchorPoint = .zero
        fill.masksToBounds = true
        layer?.addSublayer(fill)
        highlights.lineWidth = 3
        fill.addSublayer(highlights)
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { nil }

    func update(fraction: Double?, moving: Bool) {
        let previous = self.fraction
        self.fraction = fraction
        self.moving = moving
        if let previous, let fraction {
            drawFill(animated: moving && fraction > previous)
        } else {
            drawFill(animated: false)
        }
        updateMotion()
    }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.cornerRadius = bounds.height / 2
        let stripes = CGMutablePath()
        for x in stride(from: CGFloat(-24), through: bounds.width + 12, by: 12) {
            stripes.move(to: CGPoint(x: x, y: 0))
            stripes.addLine(to: CGPoint(x: x + 4, y: bounds.height))
        }
        highlights.path = stripes
        CATransaction.commit()
        drawFill(animated: false)
        updateMotion()
    }

    private func drawFill(animated: Bool) {
        let width = bounds.width * (fraction ?? 0.26)
        let start = fill.presentation()?.bounds.width ?? fill.bounds.width
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fill.position.x = fraction == nil ? (bounds.width - width) / 2 : 0
        fill.cornerRadius = fraction == nil ? bounds.height / 2 : 0
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = NSColor.labelColor.withAlphaComponent(0.11).cgColor
            fill.backgroundColor = EbbTheme.nativeTide.withAlphaComponent(fraction == nil ? 0.19 : 1).cgColor
            highlights.strokeColor = (fraction == nil ? EbbTheme.nativeTide : NSColor.white.withAlphaComponent(0.38)).cgColor
        }
        if width != fill.bounds.width || bounds.height != fill.bounds.height {
            fill.bounds = CGRect(x: 0, y: 0, width: width, height: bounds.height)
            fill.removeAnimation(forKey: "progress")
            fill.removeAnimation(forKey: "sweep")
            if animated && width > start && window != nil {
                let growth = CABasicAnimation(keyPath: "bounds.size.width")
                growth.fromValue = start
                growth.toValue = width
                growth.duration = 0.28
                growth.timingFunction = CAMediaTimingFunction(name: .linear)
                fill.add(growth, forKey: "progress")
            }
        }
        CATransaction.commit()
    }

    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); drawFill(animated: false) }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); updateMotion() }
    override func viewDidHide() { super.viewDidHide(); stop() }
    override func viewDidUnhide() { super.viewDidUnhide(); updateMotion() }

    func stop() { highlights.removeAllAnimations(); fill.removeAllAnimations() }

    private func updateMotion() {
        guard moving, window != nil, !isHiddenOrHasHiddenAncestor else { stop(); return }
        if fraction == nil {
            highlights.removeAnimation(forKey: "flow")
            guard bounds.width > 0, fill.animation(forKey: "sweep") == nil else { return }
            let sweep = CABasicAnimation(keyPath: "position.x")
            sweep.fromValue = 0
            sweep.toValue = bounds.width - fill.bounds.width
            sweep.duration = 1.15
            sweep.autoreverses = true
            sweep.repeatCount = .infinity
            sweep.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            fill.add(sweep, forKey: "sweep")
            return
        }
        fill.removeAnimation(forKey: "sweep")
        guard highlights.animation(forKey: "flow") == nil else { return }
        let flow = CABasicAnimation(keyPath: "transform.translation.x")
        flow.fromValue = 0
        flow.toValue = 12
        flow.duration = 0.58
        flow.repeatCount = .infinity
        flow.timingFunction = CAMediaTimingFunction(name: .linear)
        highlights.add(flow, forKey: "flow")
    }
}
