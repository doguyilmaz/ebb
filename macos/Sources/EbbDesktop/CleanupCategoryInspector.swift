import SwiftUI

struct CleanupCategoryInspector: View {
    @ObservedObject var store: EbbStore
    let group: CleanupGroup
    let scope: CleanupReviewScope
    let showSummary: () -> Void
    let inspect: (String) -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                Image(systemName: EbbCategory.symbol(group.category)).font(.system(size: 25)).foregroundStyle(EbbTheme.tide)
                    .frame(width: 44, height: 44).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text(EbbCategory.title(group.category)).font(EbbTheme.title).lineLimit(2).truncationMode(.middle)
                        .accessibilityAddTraits(.isHeader)
                    Text("\(group.findings.count.formatted()) items").font(EbbTheme.caption).foregroundStyle(EbbTheme.muted)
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
                    .background(ScrollBottomFadeAnchor(color: EbbTheme.nativePanel).frame(width: 0, height: 0))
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
                    let count = group.eligibleIDs.count
                    CleanupReviewButton(store: store, selection: CleanupReviewSelection(group.findings), scope: scope,
                        title: count == 1 ? "Review 1 item…" : "Review all \(count.formatted()) items…",
                        inspectionKey: "category:" + group.category)
                        .buttonStyle(EbbButtonStyle(tone: store.selectedFindings.isEmpty ? .primary : .secondary))
                }
            }.frame(height: CleanupWorkspaceMetrics.footerHeight).padding(.horizontal, CleanupWorkspaceMetrics.inspectorInset)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
