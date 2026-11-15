import EbbCore
import SwiftUI

struct OverviewView: View {
    @ObservedObject var store: EbbStore
    @State private var showDetails: Bool

    init(store: EbbStore, showDetails: Bool = false) {
        self.store = store; _showDetails = State(initialValue: showDetails)
    }

    var body: some View {
        if let snapshot = store.status?.last, let disk = store.volume {
            GeometryReader { geometry in
                Group {
                    if showDetails {
                        WorkspaceScrollView { dashboard(snapshot: snapshot, disk: disk, width: geometry.size.width, chartHeight: 368) }
                    } else {
                        dashboard(snapshot: snapshot, disk: disk, width: geometry.size.width, chartHeight: max(296, min(368, geometry.size.height - 408)))
                    }
                }
            }
        } else if store.loading {
            ProgressView("Opening your scan…").frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScanWelcomeView(store: store)
        }
    }
    private func dashboard(snapshot: Meta, disk: StorageBreakdown, width: CGFloat, chartHeight: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Storage").font(.system(size: 22, weight: .semibold)).frame(height: 26, alignment: .leading)
            HStack(alignment: .center, spacing: 22) {
                DashboardStorageView(store: store, disk: disk, snapshot: snapshot)
                DashboardCleanupView(store: store)
            }.frame(height: 264)
            HStack(alignment: .top, spacing: 18) {
                DashboardMapView(store: store, snapshot: snapshot, overviewHeight: chartHeight).frame(width: max(340, (width - 62) * 0.57))
                AgeChartView(buckets: store.ages?.buckets ?? [], expand: { store.expandedChart = .ages }, overviewHeight: chartHeight)
            }
            DisclosureGroup(isExpanded: $showDetails) {
                HStack(alignment: .top, spacing: 18) {
                    DashboardCategoriesView(store: store)
                    EbbCard {
                        HStack {
                            Text("Since the previous scan").font(.system(size: 14, weight: .semibold))
                            Spacer()
                            Button("History") { store.section = .history }.buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
                        }
                        if let diff = store.latestDiff { HistoryChanges(diff: diff, open: { path in Task { await store.openFolder(path) } }) }
                        else if store.loading { Text("Comparing scans…").foregroundStyle(EbbTheme.muted) }
                        else { Text("Scan again to see what grew and what shrank.").foregroundStyle(EbbTheme.muted) }
                    }
                }.padding(.top, 14)
            } label: {
                Text("More about this scan").font(.system(size: 14, weight: .medium)).foregroundStyle(EbbTheme.muted).frame(height: 20)
            }.tint(EbbTheme.tide)
        }.padding(22)
    }
}
