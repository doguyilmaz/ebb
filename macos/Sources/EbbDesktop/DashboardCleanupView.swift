import EbbCore
import SwiftUI

struct DashboardCleanupView: View {
    @ObservedObject var store: EbbStore
    private var phase: OverviewReadPhase { store.overviewPhase(.findings) }
    private var groups: Int { store.findings.filter(\.canReview).count }
    private var explanation: String {
        switch phase {
        case .pending: "Checking what can be reviewed…"
        case .failed: "Cleanup findings couldn’t be read."
        case .ready: groups == 0 ? "No removable files were found in this scan." : "See the exact files before choosing what to remove."
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(phase == .ready ? "Ready to review" : "Clean up").font(.system(size: 17, weight: .semibold)).foregroundStyle(EbbTheme.tide)
            Text(phase == .ready ? DiskFormat.bytes(store.reclaimable) : "—").font(EbbTheme.number(32)).monospacedDigit()
            Text(explanation)
                .font(.system(size: 14)).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button {
                store.findingsState.safety = "all"
                store.findingsState.filter = ""
                store.findingCategory = nil
                store.section = .findings
            } label: {
                HStack { Text("Review files"); Spacer(); Image(systemName: "arrow.right") }.font(.system(size: 14, weight: .semibold))
            }.buttonStyle(.borderedProminent).controlSize(.regular).tint(EbbTheme.tideFill).disabled(phase != .ready || groups == 0 || store.working)
            Text("Nothing is removed without review.").font(.system(size: 12)).foregroundStyle(EbbTheme.muted)
        }.frame(maxWidth: .infinity).frame(height: 184, alignment: .topLeading)
    }
}
