import Charts
import EbbCore
import SwiftUI

@available(macOS 13.0, *)
struct AgeChartPlot: View {
    let buckets: [AgeBucket]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Chart(Array(buckets.enumerated()), id: \.offset) { index, bucket in
            BarMark(x: .value("Changed", bucket.label), y: .value("Size", Double(bucket.bytes)), width: .ratio(0.55))
                .foregroundStyle(LinearGradient(colors: [EbbTheme.tide, EbbTheme.tide.opacity(0.55)], startPoint: .top, endPoint: .bottom))
                .cornerRadius(4)
                .accessibilityLabel(bucket.label).accessibilityValue(DiskFormat.bytes(bucket.bytes))
        }
        .chartYScale(domain: 0...max(1, Double(buckets.map(\.bytes).max() ?? 1)) * 1.12)
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(EbbTheme.line)
                AxisValueLabel {
                    if let bytes = value.as(Double.self) { Text(DiskFormat.bytes(Int64(bytes))).font(.caption2) }
                }
            }
        }
        .chartXAxis { AxisMarks { _ in AxisValueLabel().font(.caption2) } }
        .frame(height: 165)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.22), value: buckets)
    }
}
