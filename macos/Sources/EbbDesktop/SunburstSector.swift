import SwiftUI

struct SunburstSector: Shape {
    let start: Double
    let end: Double
    let inner: CGFloat
    let outer: CGFloat

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var path = Path()
        path.move(to: CGPoint(x: center.x + inner * cos(start), y: center.y + inner * sin(start)))
        path.addLine(to: CGPoint(x: center.x + outer * cos(start), y: center.y + outer * sin(start)))
        path.addArc(center: center, radius: outer, startAngle: .radians(start), endAngle: .radians(end), clockwise: false)
        path.addLine(to: CGPoint(x: center.x + inner * cos(end), y: center.y + inner * sin(end)))
        path.addArc(center: center, radius: inner, startAngle: .radians(end), endAngle: .radians(start), clockwise: true)
        path.closeSubpath()
        return path
    }
}
