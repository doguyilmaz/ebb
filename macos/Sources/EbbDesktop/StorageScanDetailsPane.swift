import EbbCore
import SwiftUI

struct StorageScanDetailsPane<Back: View>: View {
    @ObservedObject var store: EbbStore
    let snapshot: Meta
    let close: () -> Void
    @ViewBuilder let back: () -> Back

    var body: some View {
        GeometryReader { geometry in
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .center, spacing: 20) {
                    back()
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Scan details").font(EbbTheme.title).accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("storage.scan-details-title")
                        Text(DiskFormat.locationName(snapshot.root))
                            .font(EbbTheme.caption).foregroundStyle(EbbTheme.muted)
                            .lineLimit(1).truncationMode(.middle).help(snapshot.root)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.frame(height: 60)
                HStack(alignment: .top, spacing: 18) {
                    DashboardCategoriesView(store: store)
                        .frame(width: StorageWorkspaceLayout.inspectorWidth(in: geometry.size.width))
                    comparison
                }.frame(maxHeight: .infinity, alignment: .top)
            }.padding(.horizontal, StorageWorkspaceLayout.inset)
                .padding(.vertical, StorageWorkspaceLayout.bottomInset)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(EbbTheme.paper)
        .onExitCommand(perform: close)
    }

    private var comparison: some View {
        EbbCard {
            HStack(spacing: 12) {
                Text("Since the previous scan").font(EbbTheme.body.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Button("Open History") { store.section = .history }
                    .buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
            }.frame(minHeight: 22)
            comparisonBody
        }
    }

    @ViewBuilder private var comparisonBody: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch store.overviewPhase(.comparison) {
            case .pending:
                Text("Comparing scans…").foregroundStyle(EbbTheme.muted)
            case .failed:
                Text("Scan comparison unavailable.").foregroundStyle(EbbTheme.muted)
                Button("Retry comparison", action: store.retryOverviewComparison)
                    .buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
            case .ready:
                if let diff = store.latestDiff, diff.to.id == snapshot.id, diff.from != nil {
                    if diff.changes.count > 6 {
                        WorkspaceScrollView {
                            VStack(alignment: .leading, spacing: 0) { changes(diff) }
                        }
                    } else {
                        changes(diff)
                    }
                } else {
                    Text("Scan again to see what grew and what shrank.").foregroundStyle(EbbTheme.muted)
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func changes(_ diff: DiffResponse) -> some View {
        HistoryChanges(diff: diff, open: { path in Task { await store.openFolder(path) } })
    }
}
