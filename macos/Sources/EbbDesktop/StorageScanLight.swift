import AppKit
import SwiftUI

/// Only this overlay observes scan samples. The capacity field keeps its own data and hit target.
struct StorageScanLight: NSViewRepresentable {
    @ObservedObject var live: LiveScanState
    let grid: StorageMosaicField.Grid
    let used: Range<Int>
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> StorageScanLightView { StorageScanLightView(frame: .zero) }

    func updateNSView(_ view: StorageScanLightView, context: Context) {
        view.update(grid: grid, used: used, dark: scheme == .dark,
                    fraction: ScanMeter.fraction(live.progress),
                    active: live.progress != nil && live.command != .stopping && !reduceMotion)
    }

    static func dismantleNSView(_ view: StorageScanLightView, coordinator: ()) { view.stop() }
}

final class StorageScanLightView: NSView {
    private let crest = CAGradientLayer()
    private let cells = CAShapeLayer()
    private var grid: StorageMosaicField.Grid?
    private var used = 0..<0
    private var dark: Bool?
    private var extent: CGFloat = 0
    private var fraction: Double?
    private var active = false
    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.mask = cells
        crest.startPoint = CGPoint(x: 0, y: 0.5)
        crest.endPoint = CGPoint(x: 1, y: 0.5)
        crest.setAffineTransform(CGAffineTransform(a: 1, b: 0, c: -0.38, d: 1, tx: 0, ty: 0))
        layer?.addSublayer(crest)
        setAccessibilityElement(false)
    }

    required init?(coder: NSCoder) { nil }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func update(grid: StorageMosaicField.Grid, used: Range<Int>, dark: Bool, fraction: Double?, active: Bool) {
        guard active, grid.size.width > 0, grid.size.height > 0, !used.isEmpty else {
            self.active = false
            stop()
            return
        }
        let resized = self.grid != grid || self.used != used
        let newStyle = self.dark != dark || (self.fraction == nil) != (fraction == nil)
        let previous = self.active ? self.fraction : nil
        self.active = true
        self.fraction = fraction
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        if resized {
            self.grid = grid
            self.used = used
            let path = CGMutablePath()
            for index in used {
                let rect = grid.cell(index, free: false)
                let radius = rect.width * 0.23
                path.addRoundedRect(in: rect, cornerWidth: radius, cornerHeight: radius)
            }
            cells.frame = CGRect(origin: .zero, size: grid.size)
            cells.path = path
            extent = grid.dx * ceil(CGFloat(used.count) / CGFloat(grid.rows))
            crest.bounds = CGRect(x: 0, y: 0, width: extent * 2, height: grid.size.height)
            crest.removeAllAnimations()
        }
        if newStyle {
            self.dark = dark
            let wake = dark ? NSColor(srgbRed: 0.10, green: 0.98, blue: 0.82, alpha: 1)
                            : NSColor(srgbRed: 0.02, green: 0.42, blue: 0.53, alpha: 1)
            let glint = dark ? NSColor.white : NSColor(srgbRed: 0.29, green: 1, blue: 0.92, alpha: 1)
            let trail = wake.withAlphaComponent(fraction == nil ? 0 : 0.24)
            crest.colors = [trail, trail, wake.withAlphaComponent(0.58), glint.withAlphaComponent(0.92),
                            wake.withAlphaComponent(0.0)].map(\.cgColor)
            crest.locations = [0, 0.39, 0.478, 0.5, 0.519]
        }
        // Settle the highlight as enumeration ends, while the final cells are still in place.
        let opacity: Float = fraction == 1 ? 0 : 1
        if crest.opacity != opacity {
            crest.removeAnimation(forKey: "settle")
            if opacity == 0, !resized, window != nil {
                let fade = CABasicAnimation(keyPath: "opacity")
                fade.fromValue = crest.opacity
                fade.toValue = opacity
                fade.duration = EbbMotion.fadeDuration
                crest.add(fade, forKey: "settle")
            }
            crest.opacity = opacity
        }
        let position = extent * (fraction ?? 0.5)
        let start = crest.presentation()?.position.x ?? crest.position.x
        crest.position = CGPoint(x: position, y: grid.size.height / 2)
        if !resized, let previous, let fraction, fraction > previous, start < position, window != nil {
            let slide = CABasicAnimation(keyPath: "position.x")
            slide.fromValue = start
            slide.toValue = position
            slide.duration = 0.28
            slide.timingFunction = CAMediaTimingFunction(name: .linear)
            crest.add(slide, forKey: "advance")
        }
        updateMotion()
    }

    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); updateMotion() }
    override func viewDidHide() { super.viewDidHide(); stop() }
    override func viewDidUnhide() { super.viewDidUnhide(); updateMotion() }

    func stop() {
        crest.isHidden = true
        crest.removeAllAnimations()
    }

    private func updateMotion() {
        guard active, window != nil, !isHiddenOrHasHiddenAncestor else { stop(); return }
        crest.isHidden = false
        if fraction != nil { crest.removeAnimation(forKey: "sweep"); return }
        crest.removeAnimation(forKey: "advance")
        guard crest.animation(forKey: "sweep") == nil else { return }
        let sweep = CABasicAnimation(keyPath: "position.x")
        sweep.fromValue = -extent * 0.15
        sweep.toValue = extent * 1.28
        sweep.duration = 2.4
        sweep.repeatCount = .infinity
        sweep.timingFunction = CAMediaTimingFunction(name: .linear)
        crest.add(sweep, forKey: "sweep")
    }
}
