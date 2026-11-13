import EbbCore
import SwiftUI

struct OverviewView: View {
    @ObservedObject var store: EbbStore
    @State private var showDetails = false

    var body: some View {
        if let snapshot = store.status?.last, let disk = store.volume {
            GeometryReader { geometry in
                WorkspaceScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        Text("Storage").font(.system(size: 22, weight: .semibold)).padding(.top, 2)
                        HStack(alignment: .center, spacing: 22) {
                            DashboardStorageView(store: store, disk: disk, snapshot: snapshot)
                            DashboardCleanupView(store: store)
                        }
                        HStack(alignment: .top, spacing: 18) {
                            DashboardMapView(store: store, snapshot: snapshot).frame(width: max(340, (geometry.size.width - 62) * 0.57))
                            AgeChartView(buckets: store.ages?.buckets ?? [], expand: { store.expandedChart = .ages })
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
                            Text("More about this scan").font(.system(size: 14, weight: .medium)).foregroundStyle(EbbTheme.muted)
                        }.tint(EbbTheme.tide)
                    }.padding(22)
                }
            }
        } else if store.loading {
            ProgressView("Opening your scan…").frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScanWelcomeView(store: store)
        }
    }
}
