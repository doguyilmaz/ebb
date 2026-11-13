import EbbCore
import SwiftUI

struct DashboardCleanupView: View {
    @ObservedObject var store: EbbStore
    private var groups: Int { store.findings.filter(\.canReview).count }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Ready to review", systemImage: "sparkles").font(.system(size: 14, weight: .semibold)).foregroundStyle(EbbTheme.tide)
            Text(DiskFormat.bytes(store.reclaimable)).font(EbbTheme.number(36)).monospacedDigit()
            Text(groups == 0 ? "No removable groups were found in the files included in this scan." : "\(groups) groups of files, from app caches to old installers. You choose what goes.")
                .font(.system(size: 14)).foregroundStyle(EbbTheme.muted).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button {
                store.findingsState.safety = "all"
                store.findingsState.filter = ""
                store.findingCategory = nil
                store.section = .findings
            } label: {
                HStack { Text("Review files"); Spacer(); Image(systemName: "arrow.right") }.font(.system(size: 14, weight: .semibold))
            }.buttonStyle(.borderedProminent).controlSize(.regular).tint(EbbTheme.tide).disabled(groups == 0 || store.working)
            Text("Nothing is removed without review.").font(.system(size: 12)).foregroundStyle(EbbTheme.muted)
        }.padding(22).frame(width: 340, height: 260, alignment: .leading)
            .background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(EbbTheme.tide.opacity(0.23), lineWidth: 0.7))
    }
}
