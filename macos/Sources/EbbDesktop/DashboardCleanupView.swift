import EbbCore
import SwiftUI

struct DashboardCleanupView: View {
    @ObservedObject var store: EbbStore
    let snapshot: Meta
    private var phase: OverviewReadPhase {
        store.status?.last?.id == snapshot.id ? store.overviewPhase(.findings) : .pending
    }
    private var reviewableCount: Int { store.findings.lazy.filter(\.canReview).count }
    private func explanation(count: Int) -> String {
        if phase == .pending { return "Checking for cleanup suggestions…" }
        if phase == .ready && count > 0 {
            return "\(count.formatted()) \(count == 1 ? "suggestion" : "suggestions") to review"
        }
        return "You can review individual files from this scan."
    }

    var body: some View {
        let count = reviewableCount
        let hasSuggestions = phase == .ready && count > 0
        let browseFiles = phase != .pending && !hasSuggestions
        VStack(alignment: .leading, spacing: 9) {
            Text("Cleanup review").font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
            Group {
                if hasSuggestions {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(DiskFormat.bytes(store.reclaimable)).font(EbbTheme.display).monospacedDigit()
                        Text("estimated").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                    }
                } else {
                    Text(phase == .pending ? "—" : phase.error != nil ? "Suggestions unavailable" : "No suggestions")
                        .font(EbbTheme.title).lineLimit(1)
                }
            }
            .frame(height: 36, alignment: .leading).accessibilityElement(children: .combine)
            Text(explanation(count: count))
                .font(.system(size: 14)).foregroundStyle(EbbTheme.secondary).lineLimit(2)
            Spacer(minLength: 0)
            Button {
                Task {
                    guard store.status?.last?.id == snapshot.id, !store.working else { return }
                    if browseFiles { await store.showFolderContents(snapshot.root) }
                    else { store.showCleanup() }
                }
            } label: {
                HStack { Text(browseFiles ? "Browse files" : "Review suggestions"); Spacer(); Image(systemName: "arrow.right") }
                    .font(.system(size: 14, weight: .semibold))
            }.buttonStyle(.borderedProminent).controlSize(.large).tint(EbbTheme.tideFill)
                .disabled(phase == .pending || store.working)
            Text("Files stay in place until you confirm.").font(.system(size: 12)).foregroundStyle(EbbTheme.muted)
        }.frame(maxWidth: .infinity).frame(height: 184, alignment: .topLeading)
    }
}
