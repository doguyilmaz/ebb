import EbbCore
import SwiftUI

struct EbbWorkspaceView: View {
    @ObservedObject var store: EbbStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            WorkspaceNavigation(selection: $store.section)
            VStack(spacing: 0) {
                ZStack {
                    content.frame(maxWidth: .infinity, maxHeight: .infinity)
                        .id(store.section)
                        .opacity(store.expandedChart == nil ? 1 : 0)
                        .allowsHitTesting(store.expandedChart == nil)
                        .accessibilityHidden(store.expandedChart != nil)
                    if let chart = store.expandedChart {
                        ExpandedChartPane(store: store, chart: chart).transition(.opacity)
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: store.expandedChart)

                statusBar
            }
        }.font(EbbTheme.body()).foregroundStyle(EbbTheme.ink).background(EbbTheme.paper)
            .buttonStyle(EbbButtonStyle())
            .navigationTitle("ebb")
            .toolbar { WorkspaceToolbar(store: store) }
    }

    private var statusBar: some View {
        HStack(spacing: 8) {
            if store.loading { ProgressView().controlSize(.mini) }
            Text(store.pendingFolderPath.map { "Opening " + DiskFormat.locationName($0) } ?? (store.section == .explore ? DiskFormat.locationName(store.path) : store.status?.last.map { DiskFormat.locationName($0.root) } ?? "Ready to scan"))
                .font(.system(size: 12)).lineLimit(1).truncationMode(.middle).help(store.section == .explore ? store.path : store.status?.last?.root ?? "")
            Spacer()
            if let warning = store.eventWarning {
                Button("Reconnect") { Task { await store.reconnect() } }.help(warning)
                    .disabled(store.cleaning || store.busyAction != nil)
            } else if !store.pendingPlans.isEmpty {
                Menu("\(store.pendingPlans.count) awaiting review") {
                    ForEach(store.pendingPlans) { plan in
                        Button(DiskFormat.bytes(plan.bytes)) { store.reviewExternal(plan) }
                    }
                }.fixedSize()
            }
            let selected = store.selectedPaths.count + store.selectedFindings.count
            if selected > 0 {
                Button("Review \(selected) selected") { Task { await store.reviewSelection() } }
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(EbbTheme.tide).disabled(store.working)
            } else if let last = store.status?.last {
                Text("\(last.files.formatted()) \(last.files == 1 ? "file" : "files")").font(EbbTheme.body(10)).fixedSize()
                Circle().fill(EbbTheme.line).frame(width: 3, height: 3)
                Text("\(DiskFormat.bytes(last.free)) free").font(EbbTheme.body(10)).monospacedDigit()
            }
            if store.status?.sandboxed == true { Text("Demo").font(EbbTheme.strong(10)).foregroundStyle(EbbTheme.tide) }
        }.foregroundStyle(EbbTheme.muted).padding(.horizontal, 18).frame(height: 32).background(EbbTheme.panel).buttonStyle(.borderless)
            .overlay(alignment: .top) { Rectangle().fill(EbbTheme.line).frame(height: 1) }
    }

    @ViewBuilder private var content: some View {
        switch store.section {
        case .overview: OverviewView(store: store)
        case .explore: ExploreView(store: store)
        case .findings: FindingsView(store: store)
        case .apps: InstalledAppsView(store: store)
        case .duplicates: DuplicatesView(store: store)
        case .sources: SourcesView(store: store)
        case .history: HistoryView(store: store)
        case .activity: ActivityView(store: store)
        case .settings: PreferencesView(store: store)
        case .background: BackgroundItemsView(store: store)
        case .maintenance: MaintenanceView(store: store)
        }
    }
}
