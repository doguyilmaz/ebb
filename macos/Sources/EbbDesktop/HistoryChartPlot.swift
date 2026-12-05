import Charts
import EbbCore
import SwiftUI

@available(macOS 13.0, *)
struct HistoryChartPlot: View {
    let snapshots: [Meta]
    let from: String
    let to: String
    let pick: (Meta) -> Void
    var height: CGFloat = 195

    private var timeSpan: Double {
        let times = snapshots.map { DiskFormat.timestamp($0.time) }
        return (times.max() ?? 0) - (times.min() ?? 0)
    }

    private var showSeconds: Bool { timeSpan < 300 || DiskFormat.sharesMinute(snapshots.map(\.time)) }

    var body: some View {
        Chart(Array(snapshots.reversed())) { snapshot in
            let date = Date(timeIntervalSince1970: DiskFormat.timestamp(snapshot.time))
            AreaMark(x: .value("Scan", date), y: .value("Visible", Double(snapshot.scanned)))
                .interpolationMethod(.monotone)
                .foregroundStyle(LinearGradient(colors: [EbbTheme.tide.opacity(0.16), EbbTheme.tide.opacity(0.01)], startPoint: .top, endPoint: .bottom))
            LineMark(x: .value("Scan", date), y: .value("Visible", Double(snapshot.scanned)))
                .interpolationMethod(.monotone).lineStyle(StrokeStyle(lineWidth: 2)).foregroundStyle(EbbTheme.tide)
            PointMark(x: .value("Scan", date), y: .value("Visible", Double(snapshot.scanned)))
                .symbolSize(snapshot.id == from || snapshot.id == to ? 55 : 18)
                .foregroundStyle(snapshot.id == to ? EbbTheme.tide : snapshot.id == from ? EbbTheme.ink : EbbTheme.tide.opacity(0.5))
                .accessibilityLabel(showSeconds ? DiskFormat.dateWithSeconds(snapshot.time) : DiskFormat.date(snapshot.time))
                .accessibilityValue((snapshot.id == from ? "From, " : snapshot.id == to ? "To, " : "") + DiskFormat.bytes(snapshot.scanned))
        }
        .chartYScale(domain: 0...max(1, Double(snapshots.map(\.scanned).max() ?? 1)) * 1.15)
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(EbbTheme.line)
                AxisValueLabel { if let bytes = value.as(Double.self) { Text(DiskFormat.axisBytes(bytes)).font(.system(size: 12)) } }
            }
        }
        .chartXAxis {
            AxisMarks(preset: .aligned, values: .automatic(desiredCount: 4)) {
                if timeSpan > 31_536_000 { AxisValueLabel(format: .dateTime.month(.abbreviated).year(.twoDigits)).font(.system(size: 12)) }
                else if timeSpan > 86_400 { AxisValueLabel(format: .dateTime.month(.abbreviated).day()).font(.system(size: 12)) }
                else if showSeconds { AxisValueLabel(format: .dateTime.hour().minute().second()).font(.system(size: 12)) }
                else { AxisValueLabel(format: .dateTime.hour().minute()).font(.system(size: 12)) }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Color.clear.contentShape(Rectangle()).gesture(DragGesture(minimumDistance: 0).onEnded { value in
                    let offset = value.location.x - geometry[proxy.plotAreaFrame].origin.x
                    if let date: Date = proxy.value(atX: offset), let nearest = snapshots.min(by: { abs(DiskFormat.timestamp($0.time) - date.timeIntervalSince1970) < abs(DiskFormat.timestamp($1.time) - date.timeIntervalSince1970) }) { pick(nearest) }
                })
            }
        }
        .frame(height: height)
    }
}
