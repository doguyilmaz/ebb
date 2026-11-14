import SwiftUI

struct CleanupCategoryInspector: View {
    @ObservedObject var store: EbbStore
    let group: CleanupGroup
    let inspect: (String) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                Image(systemName: EbbCategory.symbol(group.category)).font(.system(size: 25)).foregroundStyle(EbbTheme.blue)
                    .frame(width: 44, height: 44).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text(EbbCategory.title(group.category)).font(.system(size: 22, weight: .semibold))
                    Text("\(group.findings.count) cleanup items · inspect each before choosing").font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Text(DiskFormat.bytes(group.bytes)).font(.system(size: 23, weight: .medium)).monospacedDigit()
            }.frame(height: 76).padding(.horizontal, 24).padding(.top, 16).padding(.bottom, 14)
            Divider()
            WorkspaceScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(group.findings) { finding in
                        Button { inspect("finding:" + finding.id) } label: {
                            HStack(alignment: .top, spacing: 16) {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(finding.title).font(.system(size: 15, weight: .medium)).foregroundStyle(EbbTheme.ink).lineLimit(2)
                                    Text(finding.why).font(.system(size: 14)).foregroundStyle(EbbTheme.muted).lineLimit(2)
                                    HStack { EbbBadge(text: finding.safety); if finding.ignored { Text("Ignored").font(.system(size: 13)).foregroundStyle(EbbTheme.muted) } }
                                }.frame(maxWidth: .infinity, alignment: .leading)
                                VStack(alignment: .trailing, spacing: 14) {
                                    Text(DiskFormat.bytes(finding.bytes)).font(.system(size: 14, weight: .medium)).foregroundStyle(EbbTheme.ink).monospacedDigit()
                                    Image(systemName: "chevron.right").font(.system(size: 11)).foregroundStyle(EbbTheme.muted)
                                }
                            }.contentShape(Rectangle()).padding(.vertical, 20)
                        }.buttonStyle(.plain)
                        Divider()
                    }
                }.padding(.horizontal, 24)
            }
            Divider()
            HStack(spacing: 16) {
                Text("Ignored items and guidance stay excluded.").font(.system(size: 12)).foregroundStyle(EbbTheme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if group.eligibleIDs.isEmpty {
                    Text("Guidance only").font(.system(size: 14, weight: .medium)).foregroundStyle(EbbTheme.muted)
                } else {
                    CleanupReviewButton(store: store, selection: CleanupReviewSelection(group.findings), title: "Review all \(group.eligibleIDs.count) items…")
                }
            }.frame(height: 72).padding(.horizontal, 24)
        }.frame(maxWidth: .infinity, maxHeight: .infinity).background(EbbTheme.panel.opacity(0.55))
    }
}
