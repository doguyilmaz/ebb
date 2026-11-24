import SwiftUI

struct CleanupCategoryInspector: View {
    @ObservedObject var store: EbbStore
    let group: CleanupGroup
    let showSummary: () -> Void
    let inspect: (String) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                Image(systemName: EbbCategory.symbol(group.category)).font(.system(size: 25)).foregroundStyle(EbbTheme.tide)
                    .frame(width: 44, height: 44).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text(EbbCategory.title(group.category)).font(EbbTheme.title)
                    Text("\(group.findings.count) items").font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                }.frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .trailing, spacing: 4) {
                    Text(DiskFormat.bytes(group.bytes)).font(EbbTheme.number)
                    Text("Estimated size").font(.system(size: 12)).foregroundStyle(EbbTheme.muted)
                }.fixedSize()
            }.frame(height: CleanupWorkspaceMetrics.inspectorHeadingHeight).padding(.horizontal, CleanupWorkspaceMetrics.inspectorInset)
            HStack(spacing: 20) {
                Text("Item").font(.system(size: 13, weight: .medium))
                Spacer()
                Button("Cleanup summary", action: showSummary).buttonStyle(.borderless)
                Text("Size").font(.system(size: 13, weight: .medium)).foregroundStyle(EbbTheme.muted)
                    .padding(.trailing, 24)
            }.padding(.horizontal, CleanupWorkspaceMetrics.inspectorInset).frame(height: CleanupWorkspaceMetrics.inspectorNavigationHeight)
            WorkspaceDivider()
            WorkspaceScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(group.findings) { finding in
                        CleanupCategoryRow(finding: finding) { inspect("finding:" + finding.id) }
                    }
                }.padding(.horizontal, CleanupWorkspaceMetrics.inspectorInset)
            }
            WorkspaceDivider()
            HStack(spacing: 16) {
                if group.eligibleIDs.count < group.findings.count {
                    Text("\(group.eligibleIDs.count) available to review").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                }
                Spacer(minLength: 0)
                if group.eligibleIDs.isEmpty {
                    Text("No items to review").font(.system(size: 14, weight: .medium)).foregroundStyle(EbbTheme.muted)
                } else {
                    CleanupReviewButton(store: store, selection: CleanupReviewSelection(group.findings), title: "Review all \(group.eligibleIDs.count) items…")
                }
            }.frame(height: CleanupWorkspaceMetrics.footerHeight).padding(.horizontal, CleanupWorkspaceMetrics.inspectorInset)
        }.frame(maxWidth: .infinity, maxHeight: .infinity).background(EbbTheme.panel.opacity(0.55))
    }
}
