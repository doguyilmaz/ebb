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

    var body: some View {
        let dates = HistoryScanDates(snapshots, chart: true)
        let fallback = Date()
        Chart(dates.entries.reversed()) { entry in
            let snapshot = entry.snapshot
            let date = entry.date ?? fallback
            AreaMark(x: .value("Scan", date), y: .value("Visible", Double(snapshot.scanned)))
                .interpolationMethod(.monotone)
                .foregroundStyle(LinearGradient(colors: [EbbTheme.tide.opacity(0.16), EbbTheme.tide.opacity(0.01)], startPoint: .top, endPoint: .bottom))
            LineMark(x: .value("Scan", date), y: .value("Visible", Double(snapshot.scanned)))
                .interpolationMethod(.monotone).lineStyle(StrokeStyle(lineWidth: 2)).foregroundStyle(EbbTheme.tide)
            PointMark(x: .value("Scan", date), y: .value("Visible", Double(snapshot.scanned)))
                .symbolSize(snapshot.id == from || snapshot.id == to ? 55 : 18)
                .foregroundStyle(snapshot.id == to ? EbbTheme.tide : snapshot.id == from ? EbbTheme.ink : EbbTheme.tide.opacity(0.5))
                .accessibilityLabel(entry.label)
                .accessibilityValue((snapshot.id == from ? "From, " : snapshot.id == to ? "To, " : "") + DiskFormat.bytes(snapshot.scanned))
        }
        .chartXScale(range: .plotDimension(padding: 10))
        .chartYScale(domain: 0...max(1, Double(snapshots.map(\.scanned).max() ?? 1)) * 1.15)
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(EbbTheme.line)
                AxisValueLabel { if let bytes = value.as(Double.self) { Text(DiskFormat.axisBytes(bytes)).font(.system(size: 12)) } }
            }
        }
        .chartXAxis {
            AxisMarks(preset: .aligned, values: .automatic(desiredCount: 4)) {
                if dates.span > 31_536_000 { AxisValueLabel(format: .dateTime.month(.abbreviated).year(.twoDigits)).font(.system(size: 12)) }
                else if dates.span > 86_400 { AxisValueLabel(format: .dateTime.month(.abbreviated).day()).font(.system(size: 12)) }
                else if dates.showSeconds { AxisValueLabel(format: .dateTime.hour().minute().second()).font(.system(size: 12)) }
                else { AxisValueLabel(format: .dateTime.hour().minute()).font(.system(size: 12)) }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Color.clear.contentShape(Rectangle()).gesture(DragGesture(minimumDistance: 0).onEnded { value in
                    let offset = value.location.x - geometry[proxy.plotAreaFrame].origin.x
                    if let date: Date = proxy.value(atX: offset), let nearest = dates.nearest(to: date) { pick(nearest) }
                })
            }
        }
        .frame(height: height)
    }
}
