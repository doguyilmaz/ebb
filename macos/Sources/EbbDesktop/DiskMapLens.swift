import AppKit

/// A small set of reflections for the largest surfaces and one moving highlight.
/// The label layers stay above the light. No per-frame redraw or hit testing.
@MainActor
final class DiskMapLens {
    private let light = Reflection()
    private var facets: [Reflection] = []
    var attachedLayer: CALayer? { light.gradient.superlayer }
    var facetCount: Int { facets.count }

    private var allowed: Bool {
        !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency &&
        !NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
    }

    func finish(_ regions: [DiskMapRegion], layers: [DiskMapLayer], rings: Bool) {
        clearFacets()
        guard allowed else { return }
        // Bound the total mask area even on a maximized Retina window.
        var pixelsLeft: CGFloat = 4_000_000
        for (region, layer) in zip(regions, layers) {
            let rect = region.shapeBounds
            guard rect.width >= 64, rect.height >= 44, !region.isBranch || rings else { continue }
            let pixels = rect.width * rect.height * layer.contentsScale * layer.contentsScale
            guard pixels <= pixelsLeft else { continue }
            pixelsLeft -= pixels
            let facet = Reflection()
            let gradient = facet.gradient
            // The same incident light passes across adjacent rings. Each tile
            // has its own bevel, so the shine stops at folder boundaries.
            if rings {
                gradient.type = .conic
                let center = CGPoint(x: (layer.bounds.midX - rect.minX) / rect.width,
                                     y: (layer.bounds.midY - rect.minY) / rect.height)
                gradient.startPoint = center
                gradient.endPoint = CGPoint(x: center.x + 30 / rect.width, y: center.y + 30 / rect.height)
                gradient.locations = [0, 0.10, 0.18, 0.181, 0.36, 0.5, 0.65, 0.651, 0.8, 1]
                facet.tint(layer, stops: [0.02, 0.12, 0.22, 0.09, 0, 0.02, 0.16, 0.06, 0, 0.02])
            } else {
                gradient.startPoint = CGPoint(x: 0.2, y: 0)
                gradient.endPoint = CGPoint(x: 0.76, y: 1)
                gradient.locations = [0, 0.025, 0.32, 0.322, 0.72, 1]
                facet.tint(layer, stops: [0.32, 0.18, 0.12, 0.045, 0, 0.08])
            }
            facet.mount(region, on: layer, frame: rect)
            facets.append(facet)
            if facets.count == 10 { break }
        }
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
        for facet in facets { facet.gradient.removeFromSuperlayer() }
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
