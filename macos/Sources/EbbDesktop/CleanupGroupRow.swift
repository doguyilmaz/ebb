import EbbCore
import SwiftUI

struct CleanupGroupRow: View {
    @ObservedObject var store: EbbStore
    @ObservedObject var state: FindingsState
    let group: CleanupGroup
    @State private var hovered = false
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var expanded: Bool { state.expandedGroups.contains(group.id) }
    private var selection: CleanupGroupSelection { group.selection(in: store.selectedFindings) }
    private var uniformSafety: String? { Set(group.findings.map(\.safety)).count == 1 ? group.findings.first?.safety : nil }
    private var showsSafety: Bool { state.safety == "all" || state.safety == "user-data" }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                CleanupGroupCheckbox(title: "Select " + EbbCategory.title(group.category), selection: selection, enabled: !group.eligibleIDs.isEmpty) {
                    group.toggle(in: &store.selectedFindings)
                }.frame(width: 18, height: 18)
                Button {
                    EbbMotion.disclose(reduceMotion: reduceMotion) {
                        if expanded { state.expandedGroups.remove(group.id) } else { state.expandedGroups.insert(group.id) }
                    }
                } label: {
                    HStack(spacing: 15) {
                        Image(systemName: EbbCategory.symbol(group.category)).font(.system(size: 19, weight: .regular)).foregroundStyle(EbbTheme.blue)
                            .frame(width: 36, height: 36)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(EbbCategory.title(group.category)).underline(focused).font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(hovered || focused ? EbbTheme.tide : EbbTheme.ink)
                            Text(group.findings.prefix(2).map(\.title).joined(separator: " · ")).font(.system(size: 13)).foregroundStyle(EbbTheme.muted).lineLimit(1)
                        }
                        Spacer(minLength: 15)
                        if let safety = uniformSafety, showsSafety { EbbBadge(text: safety) }
                        Text(DiskFormat.bytes(group.bytes)).font(.system(size: 19, weight: .medium)).monospacedDigit()
                        Image(systemName: expanded ? "chevron.down" : "chevron.right").font(.system(size: 11, weight: .medium)).foregroundStyle(EbbTheme.muted).frame(width: 12)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).focused($focused).modifier(QuietFocusStyle()).onHover { hovered = $0 }
                    .accessibilityLabel("Review " + EbbCategory.title(group.category)).accessibilityValue(expanded ? "Expanded" : "Collapsed")
            }.padding(18)
            if expanded {
                Divider().padding(.horizontal, 18)
                if group.findings.count == 1, let finding = group.findings.first {
                    FindingDetailView(store: store, finding: finding).id(finding.id)
                        .padding(.leading, 100).padding(.trailing, 22).padding(.vertical, 20)
                } else {
                    ForEach(Array(group.findings.enumerated()), id: \.element.id) { index, finding in
                        if index > 0 { Divider().padding(.leading, 100).padding(.trailing, 18) }
                        FindingCheckRow(store: store, state: state, finding: finding, showsSafety: uniformSafety == nil && showsSafety)
                    }
                }
            }
        }.background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(EbbTheme.line.opacity(0.7), lineWidth: 0.5))
    }
}
