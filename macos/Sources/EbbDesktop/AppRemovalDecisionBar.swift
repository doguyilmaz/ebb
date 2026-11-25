import SwiftUI

struct AppRemovalDecisionBar<Extras: View, Evidence: View>: View {
    let title: String
    let blocked: Bool
    let includesApp: Bool
    let selectedCount: Int
    let bytes: UInt64
    let hiddenCount: Int
    var previous = false
    let reviewEnabled: Bool
    let review: () -> Void
    @ViewBuilder let extras: () -> Extras
    @ViewBuilder let evidence: () -> Evidence

    private var scope: String {
        guard selectedCount > 0 else { return "Nothing selected" }
        let selected = "\(selectedCount.formatted()) selected · \(DiskFormat.bytes(bytes))"
        let hidden = hiddenCount > 0 ? " · \(hiddenCount.formatted()) outside this view" : ""
        return (previous ? "Previous selection · " : "") + selected + hidden
    }

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: blocked ? "lock" : includesApp ? "trash" : "checklist")
                .font(.system(size: 16, weight: .medium)).frame(width: 24)
                .foregroundStyle(blocked ? EbbTheme.muted : EbbTheme.tide)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(EbbTheme.heading).lineLimit(2)
                    .foregroundStyle(blocked ? EbbTheme.secondary : EbbTheme.ink)
                Text(scope).font(EbbTheme.caption).monospacedDigit().lineLimit(2)
                    .foregroundStyle(EbbTheme.secondary).help(scope)
                evidence()
            }.frame(maxWidth: .infinity, alignment: .leading)
            extras()
            Button(includesApp || selectedCount == 0 ? "Review removal…" : "Review app data…", action: review)
                .buttonStyle(EbbButtonStyle(tone: .primary)).controlSize(.large)
                .disabled(!reviewEnabled)
        }.padding(.horizontal, 20).frame(height: AppWorkspaceMetrics.footerHeight).background(EbbTheme.panel)
    }
}
