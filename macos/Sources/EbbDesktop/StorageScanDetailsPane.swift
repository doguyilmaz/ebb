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
                    if snapshot.hasLimitedCoverage { coverageSummary }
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

    private var coverageSummary: some View {
        let summary = ScanSummary(snapshot)
        let read = summary.readIssues.map { $0.count ?? "Earlier reads had gaps" }
        let cloud = summary.onlineOnly.map { $0.counts + " online-only" }
        return VStack(alignment: .trailing, spacing: 3) {
            Label("Limited scan coverage", systemImage: "exclamationmark.circle")
                .font(EbbTheme.body.weight(.semibold)).foregroundStyle(EbbTheme.orange)
            Text([read, cloud].compactMap { $0 }.joined(separator: "  ·  "))
                .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).monospacedDigit()
        }.lineLimit(1).layoutPriority(1).accessibilityElement(children: .combine)
            .help(summary.readIssues?.explanation ?? summary.onlineOnly?.explanation ?? "")
    }

    private var matchingComparison: DiffResponse? {
        guard let diff = store.latestDiff, diff.to.id == snapshot.id, let prior = diff.from else { return nil }
        let source = HistoryScanSource(snapshot)
        return source.contains(prior) && source.contains(diff.to) ? diff : nil
    }

    private var comparison: some View {
        let diff = matchingComparison
        let coverage = diff?.from.flatMap { ScanComparisonCoverage(from: $0, to: snapshot) }
        return EbbCard {
            HStack(spacing: 12) {
                Text("Since the previous scan").font(EbbTheme.body.weight(.semibold)).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Button("Open History") { store.section = .history }
                    .buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
            }.frame(minHeight: 22)
            comparisonBody(diff, limited: coverage != nil)
            if let coverage, store.overviewPhase(.comparison) == .ready {
                ScanComparisonCoverageNote(title: coverage.title(from: "Previous", to: "Current"))
            }
        }
    }

    private func comparisonBody(_ diff: DiffResponse?, limited: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            switch store.overviewPhase(.comparison) {
            case .pending:
                Text("Comparing scans…").foregroundStyle(EbbTheme.muted)
            case .failed:
                Text("Scan comparison unavailable.").foregroundStyle(EbbTheme.muted)
                Button("Retry comparison", action: store.retryOverviewComparison)
                    .buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
            case .ready:
                if let diff {
                    if diff.changes.count > 6 {
                        WorkspaceScrollView {
                            VStack(alignment: .leading, spacing: 0) { changes(diff, limited: limited) }
                                .padding(.trailing, 20)
                        }
                        // Put the overlay scroller in the card inset, beyond the size column.
                        .padding(.trailing, -14)
                    } else {
                        changes(diff, limited: limited)
                    }
                } else {
                    Text("Scan again to compare recorded folder sizes.").foregroundStyle(EbbTheme.muted)
                }
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func changes(_ diff: DiffResponse, limited: Bool) -> some View {
        HistoryChanges(diff: diff, limitedCoverage: limited, open: { path in Task { await store.openFolder(path) } })
    }
}
