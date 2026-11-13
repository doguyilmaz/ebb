import EbbCore
import SwiftUI

struct CleanupGroupRow: View {
    @ObservedObject var store: EbbStore
    @ObservedObject var state: FindingsState
    let group: CleanupGroup
    private var expanded: Bool { state.expandedGroups.contains(group.id) }
    private var selection: CleanupGroupSelection { group.selection(in: store.selectedFindings) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                CleanupGroupCheckbox(title: "Select " + EbbCategory.title(group.category), selection: selection, enabled: !group.eligibleIDs.isEmpty) {
                    group.toggle(in: &store.selectedFindings)
                }.frame(width: 18, height: 18)
                Button {
                    if expanded { state.expandedGroups.remove(group.id) } else { state.expandedGroups.insert(group.id) }
                } label: {
                    HStack(spacing: 15) {
                        Image(systemName: EbbCategory.symbol(group.category)).font(.system(size: 19, weight: .regular)).foregroundStyle(EbbTheme.blue)
                            .frame(width: 36, height: 36).background(EbbTheme.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                        VStack(alignment: .leading, spacing: 6) {
                            Text(EbbCategory.title(group.category)).font(.system(size: 15, weight: .semibold))
                            Text(group.findings.prefix(2).map(\.title).joined(separator: " · ")).font(.system(size: 13)).foregroundStyle(EbbTheme.muted).lineLimit(1)
                        }
                        Spacer(minLength: 15)
                        Text(DiskFormat.bytes(group.bytes)).font(.system(size: 19, weight: .medium)).monospacedDigit()
                        Image(systemName: expanded ? "chevron.down" : "chevron.right").font(.system(size: 11, weight: .medium)).foregroundStyle(EbbTheme.muted).frame(width: 12)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Review " + EbbCategory.title(group.category))
            }.padding(18)
            if expanded {
                Divider().padding(.leading, 50)
                ForEach(group.findings) { finding in
                    FindingCheckRow(store: store, state: state, finding: finding)
                }
            }
        }.background(selection == .none ? EbbTheme.panel : EbbTheme.selected.opacity(0.65), in: RoundedRectangle(cornerRadius: 11))
    }
}
