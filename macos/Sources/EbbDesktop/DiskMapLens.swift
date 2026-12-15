import AppKit

/// Static branch relief and a single moving highlight.
@MainActor
final class DiskMapLens {
    private let light = Reflection()
    private(set) var facets: [CALayer] = []
    var attachedLayer: CALayer? { light.gradient.superlayer }
    var facetCount: Int { facets.count }

    private var allowed: Bool {
        !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency &&
        !NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
    }

    func finish(_ regions: [DiskMapRegion], layers: [DiskMapLayer], mode: ExplorerMode?) {
        clearFacets()
        guard let mode, mode == .treemap || mode == .icicle, allowed else { return }
        facets = DiskMapRelief.layers(for: regions, shapes: layers, mode: mode)
    }

    func show(_ region: DiskMapRegion, on shape: DiskMapLayer, animated: Bool) {
        let frame = region.shapeBounds
        guard frame.width > 3, frame.height > 3, allowed else { clear(); return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let gradient = light.gradient
        gradient.startPoint = CGPoint(x: 0.22, y: 0)
        gradient.endPoint = CGPoint(x: 0.68, y: 1)
        gradient.locations = [0, 0.34, 0.36, 1]
        light.tint(shape, stops: [0.26, 0.12, 0.015, 0.05])
        light.mount(region, on: shape, frame: frame)
        gradient.removeAllAnimations()
        if animated {
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0.35
            fade.toValue = 1
            fade.duration = 0.11
            fade.timingFunction = CAMediaTimingFunction(name: .easeOut)
            gradient.add(fade, forKey: "reveal")
        }
        CATransaction.commit()
    }

    func clear() {
        light.gradient.removeAllAnimations()
        light.gradient.removeFromSuperlayer()
        light.clip.path = nil
    }

    func clearFacets() {
        for facet in facets { facet.removeFromSuperlayer() }
        facets.removeAll(keepingCapacity: true)
    }

    @MainActor
    private final class Reflection {
        let gradient = CAGradientLayer()
        let clip = CAShapeLayer()

        init() {
            clip.fillColor = NSColor.black.cgColor
            gradient.mask = clip
        }

        func tint(_ shape: DiskMapLayer, stops: [CGFloat]) {
            // Lighten behind black labels, darken behind white ones.
            let dark = shape.nameText?.foregroundColor == NSColor.white.cgColor
            let color = dark ? NSColor.black : NSColor.white
            gradient.colors = stops.map { color.withAlphaComponent($0).cgColor }
        }

        func mount(_ region: DiskMapRegion, on shape: DiskMapLayer, frame: CGRect) {
            gradient.frame = frame
            clip.frame = gradient.bounds
            var offset = CGAffineTransform(translationX: -frame.minX, y: -frame.minY)
            clip.path = region.shape.copy(using: &offset)
            clip.contentsScale = shape.contentsScale
            shape.insertSublayer(gradient, at: 0)
        }
    }
}
