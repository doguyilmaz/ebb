import CoreGraphics
import Foundation

enum SunburstArc {
    static func path(center: CGPoint, inner: CGFloat, outer: CGFloat, start: Double, end: Double) -> CGPath {
        let path = CGMutablePath()
        path.move(to: point(center, radius: outer, angle: start))
        arc(path, center: center, radius: outer, start: start, end: end)
        path.addLine(to: point(center, radius: inner, angle: end))
        arc(path, center: center, radius: inner, start: end, end: start)
        path.closeSubpath()
        return path
    }

    private static func point(_ center: CGPoint, radius: CGFloat, angle: Double) -> CGPoint {
        CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
    }

    private static func arc(_ path: CGMutablePath, center: CGPoint, radius: CGFloat, start: Double, end: Double) {
        for step in 0..<4 {
            let a = start + (end - start) * Double(step) / 4
            let b = start + (end - start) * Double(step + 1) / 4
            let k = 4.0 / 3 * tan((b - a) / 4)
            let first = point(center, radius: radius, angle: a)
            let last = point(center, radius: radius, angle: b)
            path.addCurve(to: last,
                control1: CGPoint(x: first.x - radius * sin(a) * k, y: first.y + radius * cos(a) * k),
                control2: CGPoint(x: last.x + radius * sin(b) * k, y: last.y - radius * cos(b) * k))
        }
    }
}
