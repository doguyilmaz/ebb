import EbbCore
import SwiftUI

struct DashboardCategoriesView: View {
    @ObservedObject var store: EbbStore
    var expanded = false
    private var phase: OverviewReadPhase { store.overviewPhase(.findings) }
    private var categories: [(name: String, bytes: UInt64)] {
        guard phase == .ready else { return [] }
        return Dictionary(grouping: store.findings.filter(\.canReview), by: \.category)
            .map { (name: $0.key, bytes: $0.value.reduce(0) { $0 + $1.bytes }) }.sorted { $0.bytes > $1.bytes }
    }

    var body: some View {
        EbbCard {
            HStack {
                Text(expanded ? "Reviewable findings by category" : "Cleanup by kind").font(.system(size: 14, weight: .semibold))
                Spacer()
                if phase == .ready { Text("\(store.findings.filter(\.canReview).count) findings").font(.system(size: 13)).foregroundStyle(EbbTheme.muted) }
                if !expanded { ChartExpandButton(chart: .categories) { store.expandedChart = .categories }.disabled(phase != .ready) }
            }
            ForEach(Array(categories.prefix(expanded ? categories.count : 6).enumerated()), id: \.element.name) { index, category in
                Button { store.findingsState.safety = "all"; store.findingsState.filter = ""; store.findingCategory = category.name; store.section = .findings } label: {
                    VStack(spacing: 7) {
                        HStack {
                            Text(EbbCategory.title(category.name)).font(.system(size: 13))
                            Spacer()
                            Text(DiskFormat.bytes(category.bytes)).font(.system(size: 13, weight: .medium)).monospacedDigit()
                        }
                        GeometryReader { geometry in
                            Capsule().fill(EbbTheme.palette[index % 8].opacity(0.1))
                            Capsule().fill(EbbTheme.palette[index % 8]).frame(width: max(2, geometry.size.width * Double(category.bytes) / Double(max(1, categories.first?.bytes ?? 1))))
                        }.frame(height: 4)
                    }.padding(.vertical, 3).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            if categories.isEmpty {
                let message = phase == .pending ? "Checking cleanup findings…" : phase == .ready ? "No cleanup findings in this scan." : "Cleanup findings couldn’t be read."
                Text(message).font(.callout).foregroundStyle(EbbTheme.muted)
            }
        }
    }
}
