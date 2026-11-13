import EbbCore
import SwiftUI

struct FindingCheckRow: View {
    @ObservedObject var store: EbbStore
    @ObservedObject var state: FindingsState
    let finding: FindingView

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                EbbCheckBox(title: "Select " + finding.title, isOn: Binding(get: { store.selectedFindings.contains(finding.id) }, set: {
                    if $0 { store.selectedFindings.insert(finding.id) } else { store.selectedFindings.remove(finding.id) }
                })).disabled(!finding.canReview)
                Button {
                    if state.expanded.contains(finding.id) { state.expanded.remove(finding.id) } else { state.expanded.insert(finding.id) }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: state.expanded.contains(finding.id) ? "chevron.down" : "chevron.right").font(.system(size: 11)).foregroundStyle(EbbTheme.muted)
                        Text(finding.title).font(.system(size: 14, weight: .medium)).lineLimit(2)
                        Spacer()
                        EbbBadge(text: finding.safety)
                        Text(DiskFormat.bytes(finding.bytes)).font(.system(size: 14)).monospacedDigit().frame(width: 84, alignment: .trailing)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Details for " + finding.title)
            }.padding(.vertical, 15).padding(.leading, 50).padding(.trailing, 18)
            if state.expanded.contains(finding.id) {
                FindingDetailView(store: store, finding: finding).padding(.leading, 82).padding(.trailing, 22).padding(.bottom, 18)
            }
        }
    }
}
