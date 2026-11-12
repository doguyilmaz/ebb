import EbbCore
import SwiftUI

struct EbbWorkspaceView: View {
    @ObservedObject var store: EbbStore
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            WorkspaceNavigation(selection: $store.section)
            VStack(spacing: 0) {
                WorkspaceContextBar(store: store)
                if store.scanRunning { ScanProgressPanel(store: store).padding(.horizontal, 24).padding(.vertical, 16) }
                if let warning = store.eventWarning {
                    HStack {
                        Image(systemName: "wifi.exclamationmark")
                        Text(warning).font(EbbTheme.body(12))
                        Spacer()
                        Button("Reconnect") { Task { await store.reconnect() } }
                    }.padding(.horizontal, 22).padding(.vertical, 8).background(EbbTheme.paleOrange)
                }
                if !store.pendingPlans.isEmpty {
                    HStack {
                        Image(systemName: "checklist")
                        Text("\(store.pendingPlans.count) cleanup \(store.pendingPlans.count == 1 ? "plan is" : "plans are") waiting for approval")
                        Spacer()
                        Menu("Review") {
                            ForEach(store.pendingPlans) { plan in
                                Button(DiskFormat.bytes(plan.bytes)) { store.reviewExternal(plan) }
                            }
                        }.fixedSize()
                    }.padding(.horizontal, 22).padding(.vertical, 8).background(EbbTheme.panel)
                }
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

                if !store.selectedPaths.isEmpty || !store.selectedFindings.isEmpty { EbbSelectionTray(store: store) }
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
            Text(store.pendingFolderPath.map { "Opening " + $0 } ?? (store.section == .explore ? store.path : store.status?.last?.root ?? "Ready to scan"))
                .font(EbbTheme.mono(10)).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
            Spacer()
            if let last = store.status?.last {
                Text("Scanned \(DiskFormat.date(last.time))").font(EbbTheme.body(10)).fixedSize()
                Circle().fill(EbbTheme.line).frame(width: 3, height: 3)
                Text("\(last.files.formatted()) \(last.files == 1 ? "file" : "files")").font(EbbTheme.body(10)).fixedSize()
                Circle().fill(EbbTheme.line).frame(width: 3, height: 3)
                Text("\(DiskFormat.bytes(last.free)) free").font(EbbTheme.body(10)).monospacedDigit()
            }
            if store.status?.sandboxed == true { Text("Demo").font(EbbTheme.strong(10)).foregroundStyle(EbbTheme.tide) }
        }.foregroundStyle(EbbTheme.muted).padding(.horizontal, 18).frame(height: 32).background(EbbTheme.panel)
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
        }
    }
}
