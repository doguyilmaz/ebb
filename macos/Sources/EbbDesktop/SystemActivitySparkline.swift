import SwiftUI

struct SystemActivitySparkline: View {
    let points: [SystemActivityPoint]
    let metric: SystemActivityMetric
    var expanded = false

    var body: some View {
        Canvas { context, size in
            let top = metric.upperBound(points)
            var grid = Path()
            for fraction in [0.0, 0.5, 1.0] {
                let y = 4 + (size.height - 8) * fraction
                grid.move(to: CGPoint(x: 0, y: y)); grid.addLine(to: CGPoint(x: size.width, y: y))
            }
            context.stroke(grid, with: .color(EbbTheme.line.opacity(0.7)), lineWidth: 1)
            for series in 0...(metric == .disk || metric == .network ? 1 : 0) {
                var path = Path(), connected = false
                let start = points.first?.uptime ?? 0
                let span = max(2, (points.last?.uptime ?? start) - start)
                var previousTime: Double?
                for point in points {
                    let pair = metric.values(point)
                    guard let value = series == 0 ? pair.0 : pair.1, value.isFinite else { connected = false; continue }
                    if point.startsSession || (previousTime.map { point.uptime - $0 > 10 } ?? false) { connected = false }
                    let position = CGPoint(x: size.width * min(1, max(0, (point.uptime - start) / span)), y: 4 + (size.height - 8) * (1 - min(1, max(0, value / top))))
                    if connected { path.addLine(to: position) } else { path.move(to: position) }
                    connected = true
                    previousTime = point.uptime
                }
                context.stroke(path, with: .color(series == 0 ? metric.color : metric.secondaryColor), style: StrokeStyle(lineWidth: expanded ? 2.5 : 2, lineCap: .round, lineJoin: .round))
            }
        }.accessibilityHidden(true)
    }
}
