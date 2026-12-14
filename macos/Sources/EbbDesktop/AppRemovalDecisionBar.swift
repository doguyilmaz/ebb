import SwiftUI

struct AppRemovalDecisionBar<Extras: View, Evidence: View>: View {
    let title: String
    let blocked: Bool
    let includesApp: Bool
    let selectedCount: Int
    let bytes: UInt64?
    var selectionLink: String? = nil
    var toggleSelection: () -> Void = {}
    var previous = false
    let reviewEnabled: Bool
    let review: () -> Void
    @ViewBuilder let extras: () -> Extras
    @ViewBuilder let evidence: () -> Evidence

    private var scope: String {
        guard selectedCount > 0 else { return "Nothing selected" }
        return "\(selectedCount.formatted()) selected · \(bytes.map(DiskFormat.bytes) ?? "Size unavailable")"
    }

    var body: some View {
        HStack(spacing: 12) {
            ReviewActionMark(symbol: blocked ? "lock" : includesApp ? "trash" : "checklist",
                             tint: blocked ? EbbTheme.muted : EbbTheme.tide)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(EbbTheme.heading).lineLimit(2)
                    .foregroundStyle(blocked ? EbbTheme.secondary : EbbTheme.ink)
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(scope).font(EbbTheme.caption).monospacedDigit().lineLimit(2)
                        .foregroundStyle(EbbTheme.secondary).help(scope)
                    if let selectionLink {
                        Button(selectionLink, action: toggleSelection).buttonStyle(.borderless)
                            .font(EbbTheme.caption.weight(.medium)).foregroundStyle(EbbTheme.tide).fixedSize()
                            .help("Switch between all selected files and the previous filter")
                    }
                }
                if previous, selectedCount > 0 {
                    HStack(spacing: 10) {
                        Text("Previous selection").font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                        evidence()
                    }
                } else {
                    evidence()
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            extras()
            Button(includesApp || selectedCount == 0 ? "Review removal…" : "Review data…", action: review)
                .buttonStyle(EbbButtonStyle(tone: .primary)).controlSize(.large)
                .accessibilityHint("Shows the selected locations and their outcomes before any files move.")
                .disabled(!reviewEnabled)
        }.padding(.horizontal, 16).frame(height: AppWorkspaceMetrics.footerHeight).background(EbbTheme.panel)
    }
}

struct AppUncheckedCount: View {
    let inventory: AppFileInventory
    let selection: Set<String>

    var body: some View {
        let count = inventory.removablePaths.count - selection.count
        if count > 0 {
            Text("\(count.formatted()) unchecked")
                .font(EbbTheme.caption).monospacedDigit().foregroundStyle(EbbTheme.secondary)
                .help("Unchecked locations stay on this Mac.")
                .accessibilityHint("Unchecked locations stay on this Mac.")
        }
    }
}
