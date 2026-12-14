import AppKit

enum EbbBrandMark {
    /// The original icon's crescent/wave, drawn as vectors without its backplate.
    static func image(size: CGFloat, bands: Bool = false, monochrome: Bool = true) -> NSImage {
        artwork(size: size, part: bands ? .complete : .crescent, monochrome: monochrome)
    }

    static func artwork(size: CGFloat, part: EbbBrandPart, monochrome: Bool = false) -> NSImage {
        let bands = part != .crescent
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.saveGState()
            defer { context.restoreGState() }
            let source: CGFloat = bands ? 624 : 232
            let origin: CGFloat = bands ? 200 : 396
            context.translateBy(x: rect.minX, y: rect.maxY)
            context.scaleBy(x: rect.width / source, y: -rect.height / source)
            context.translateBy(x: -origin, y: -origin)
            if bands { drawBands(context, monochrome: monochrome, part: part) }
            if part == .complete || part == .crescent { drawCrescent(context, color: monochrome ? .black : NSColor(calibratedRed: 0.15, green: 0.71, blue: 0.69, alpha: 1)) }
            return true
        }
        image.isTemplate = monochrome
        return image
    }

    static func crescentPath() -> CGPath {
        // Join the two circle intersections directly. An even-odd fill clipped
        // by another antialiased circle leaves a hairline around the cutout.
        let outer = CGPoint(x: 512, y: 512), inner = CGPoint(x: 538.5, y: 538.5)
        let distance = hypot(inner.x - outer.x, inner.y - outer.y)
        let direction = atan2(inner.y - outer.y, inner.x - outer.x)
        let angle = acos((106 * 106 + distance * distance - 84.8 * 84.8) / (2 * 106 * distance))
        let low = direction + angle, high = direction - angle
        let first = CGPoint(x: outer.x + 106 * cos(low), y: outer.y + 106 * sin(low))
        let last = CGPoint(x: outer.x + 106 * cos(high), y: outer.y + 106 * sin(high))
        let crescent = CGMutablePath()
        crescent.addArc(center: outer, radius: 106, startAngle: low, endAngle: high + 2 * .pi, clockwise: false)
        crescent.addArc(center: inner, radius: 84.8, startAngle: atan2(last.y - inner.y, last.x - inner.x), endAngle: atan2(first.y - inner.y, first.x - inner.x), clockwise: true)
        crescent.closeSubpath()
        return crescent
    }

    static func wavePath() -> CGPath {
        let wave = CGMutablePath()
        wave.move(to: CGPoint(x: 455.8, y: 508.8))
        wave.addCurve(to: CGPoint(x: 538.9, y: 508.8), control1: CGPoint(x: 484.1, y: 497.7), control2: CGPoint(x: 510.7, y: 497.7))
        wave.addCurve(to: CGPoint(x: 622, y: 508.8), control1: CGPoint(x: 567.1, y: 519.9), control2: CGPoint(x: 593.7, y: 520))
        return wave
    }

    private static func drawCrescent(_ context: CGContext, color: NSColor) {
        context.saveGState()
        defer { context.restoreGState() }
        let circle = CGRect(x: 406, y: 406, width: 212, height: 212)
        context.setFillColor(color.cgColor)
        context.addPath(crescentPath())
        context.fillPath()
        context.addEllipse(in: circle)
        context.clip()
        context.addPath(wavePath())
        context.setStrokeColor(color.cgColor)
        context.setLineWidth(19.6)
        context.setLineCap(.round)
        context.strokePath()
    }

    private static func drawBands(_ context: CGContext, monochrome: Bool, part: EbbBrandPart) {
        let colors: [NSColor] = [
            NSColor(calibratedRed: 0.22, green: 0.85, blue: 0.78, alpha: 1),
            NSColor(calibratedRed: 0.20, green: 0.75, blue: 0.91, alpha: 1),
            NSColor(calibratedRed: 0.29, green: 0.56, blue: 0.95, alpha: 1),
            NSColor(calibratedRed: 0.48, green: 0.49, blue: 0.95, alpha: 1),
            NSColor(calibratedRed: 0.63, green: 0.49, blue: 0.94, alpha: 1),
        ]
        let inner: [(Double, Double, Int)] = [(-87.9, -6.1, 0), (-1.9, 67.9, 1), (72.1, 137.9, 2), (142.1, 197.9, 3), (202.1, 233.9, 4)]
        let outer: [(Double, Double, Int)] = [(-87.9, -48.1, 0), (-43.9, -6.1, 0), (-1.9, 33.9, 1), (38.1, 67.9, 1), (72.1, 105.9, 2), (110.1, 137.9, 2), (142.1, 169.9, 3), (174.1, 197.9, 3), (202.1, 217.9, 4), (222.1, 227.9, 4)]
        for (segments, low, high) in [(inner, CGFloat(164), CGFloat(230)), (outer, CGFloat(249), CGFloat(296))] {
            if part == .innerBand && low != 164 || part == .outerBand && low != 249 { continue }
            for (start, end, color) in segments {
                let a = CGFloat(start * .pi / 180), b = CGFloat(end * .pi / 180)
                let path = CGMutablePath()
                path.addArc(center: CGPoint(x: 512, y: 512), radius: high, startAngle: a, endAngle: b, clockwise: false)
                path.addArc(center: CGPoint(x: 512, y: 512), radius: low, startAngle: b, endAngle: a, clockwise: true)
                path.closeSubpath()
                context.addPath(path)
                context.setFillColor((monochrome ? NSColor.black : colors[color]).cgColor)
                context.fillPath()
            }
        }
    }
}
