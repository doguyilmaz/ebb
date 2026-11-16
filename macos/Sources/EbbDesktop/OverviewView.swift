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
                        WorkspaceScrollView { dashboard(snapshot: snapshot, disk: disk, width: geometry.size.width, workspaceHeight: max(524, geometry.size.height - 180)) }
                    } else {
                        dashboard(snapshot: snapshot, disk: disk, width: geometry.size.width, workspaceHeight: max(524, geometry.size.height - 180))
                    }
                }
            }
        } else if store.loading {
            ProgressView("Opening your scan…").frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScanWelcomeView(store: store)
        }
    }
    private func dashboard(snapshot: Meta, disk: StorageBreakdown, width: CGFloat, workspaceHeight: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 24) {
                VStack(alignment: .leading, spacing: 7) {
                    Text("Storage").font(.system(size: 13, weight: .medium)).foregroundStyle(EbbTheme.secondary)
                    Text(DiskFormat.locationName(snapshot.root)).font(.system(size: 25, weight: .semibold))
                        .lineLimit(1).truncationMode(.middle).help(snapshot.root)
                }
                Spacer(minLength: 16)
                StorageCapacitySummary(disk: disk, snapshot: snapshot, state: store.capacityState) { store.expandedChart = .capacity }.frame(width: 440)
            }.frame(height: 72)
            HStack(spacing: 0) {
                DashboardMapView(store: store, snapshot: snapshot, overviewHeight: workspaceHeight)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                VStack(spacing: 0) {
                    DashboardCleanupView(store: store)
                    Divider().frame(height: 40)
                    AgeChartView(buckets: store.ages?.buckets ?? [], expand: { store.expandedChart = .ages }, overviewHeight: workspaceHeight - 272, embedded: true)
                }.padding(24).frame(width: min(420, max(360, width * 0.34)), height: workspaceHeight, alignment: .top)
                    .background(EbbTheme.paper.opacity(0.5))
                    .overlay(alignment: .leading) { Rectangle().fill(EbbTheme.line.opacity(0.7)).frame(width: 0.5) }
            }.frame(height: workspaceHeight).background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 18))
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(EbbTheme.line.opacity(0.7), lineWidth: 0.5))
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
        }.padding(.horizontal, 24).padding(.vertical, 22)
    }
}
