import EbbCore
import SwiftUI

struct DashboardCleanupView: View {
    @ObservedObject var store: EbbStore
    private var phase: OverviewReadPhase { store.overviewPhase(.findings) }
    private var reviewableCount: Int { store.findings.lazy.filter(\.canReview).count }
    private func explanation(count: Int) -> String {
        switch phase {
        case .pending: "Checking what can be reviewed…"
        case .failed: "Cleanup findings couldn’t be read."
        case .ready: count == 0 ? "No files available for review in this scan."
            : "\(count.formatted()) \(count == 1 ? "finding" : "findings") to review"
        }
    }

    var body: some View {
        let count = reviewableCount
        VStack(alignment: .leading, spacing: 9) {
            Text("Cleanup review").font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(phase == .ready ? DiskFormat.bytes(store.reclaimable) : "—")
                    .font(EbbTheme.display).monospacedDigit()
                if phase == .ready && count > 0 {
                    Text("estimated").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                }
            }
            .accessibilityElement(children: .combine)
            Text(explanation(count: count))
                .font(.system(size: 14)).foregroundStyle(EbbTheme.secondary).lineLimit(2)
            Spacer(minLength: 0)
            Button {
                store.findingsState.safety = "all"
                store.findingsState.filter = ""
                store.findingCategory = nil
                store.section = .findings
            } label: {
                HStack { Text("Review files"); Spacer(); Image(systemName: "arrow.right") }.font(.system(size: 14, weight: .semibold))
            }.buttonStyle(.borderedProminent).controlSize(.large).tint(EbbTheme.tideFill)
                .disabled(phase != .ready || count == 0 || store.working)
            Text("Files stay in place until you confirm.").font(.system(size: 12)).foregroundStyle(EbbTheme.muted)
        }.frame(maxWidth: .infinity).frame(height: 184, alignment: .topLeading)
    }
}
