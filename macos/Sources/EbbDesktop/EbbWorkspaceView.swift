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
                        .disabled(store.expandedChart != nil)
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
            .modifier(BrewReviewHost(store: store))
    }

    private var statusBar: some View {
        HStack(spacing: 8) {
            ZStack {
                if store.loading { ProgressView().controlSize(.mini) }
            }.frame(width: 12, height: 12)
            if store.brewState.work != nil {
                Button(store.brewState.statusTitle) { store.section = .homebrew }.font(.system(size: 12)).lineLimit(1).help("Show the active Homebrew operation")
            } else if let work = store.backgroundItemsState.work {
                Button(work.title) { store.section = .background }.font(.system(size: 12)).lineLimit(1).help("Show the active helper request")
            } else if store.folderDuplicateSearch.isBusy {
                Button("Finding duplicates · " + (store.duplicateSearchPath.map(DiskFormat.locationName) ?? "Selected folder")) { store.section = .duplicates }
                    .font(.system(size: 12)).lineLimit(1).help("Show the active folder search")
            } else if store.brewState.hasUnreadResult && store.section != .homebrew && !store.working {
                Button(store.brewState.notice) { store.section = .homebrew }
                    .font(.system(size: 12)).lineLimit(1).truncationMode(.middle)
                    .help("Show the Homebrew result: " + store.brewState.noticeDetail)
            } else {
                Text(statusLocation).font(.system(size: 12)).lineLimit(1).truncationMode(.middle).help(statusPath ?? "")
            }
            Spacer()
            if let notice = store.currentRestoreNotice {
                Button("File restored · Review") { store.showRestoreNotice = true }
                    .font(.system(size: 13, weight: .medium)).foregroundStyle(EbbTheme.orange)
                    .popover(isPresented: $store.showRestoreNotice) {
                        RestoreNoticeView(result: notice.result, reveal: { store.reveal(notice.result.operation.path) }, scan: {
                            store.showRestoreNotice = false
                            Task { await store.scan(full: true) }
                        }, done: { store.showRestoreNotice = false; store.restoreNotice = nil }, canScan: !store.working)
                        .buttonStyle(EbbButtonStyle()).foregroundStyle(EbbTheme.ink)
                    }
            }
            if let warning = store.eventWarning {
                Button("Reconnect") { Task { await store.reconnect() } }.help(warning)
                    .disabled(!store.canReconnect)
            }
            ReviewQueueButton(store: store).fixedSize()
            let selected = store.selectedPaths.count + store.selectedFindings.count
            if selected > 0 {
                Button("Review \(selected) selected") { Task { await store.reviewSelection() } }
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(EbbTheme.tide).disabled(store.working)
            } else if let last = store.status?.last {
                Text("\(last.files.formatted()) \(last.files == 1 ? "file" : "files")").font(EbbTheme.body(12)).fixedSize()
                Circle().fill(EbbTheme.line).frame(width: 3, height: 3)
                StorageFreeSpaceLabel(state: store.capacityState, snapshot: last)
            }
            if store.status?.sandboxed == true { Text("Demo").font(EbbTheme.strong(12)).foregroundStyle(EbbTheme.tide) }
        }.foregroundStyle(EbbTheme.muted).padding(.horizontal, 18).frame(height: 36).buttonStyle(.borderless)
            .overlay(alignment: .top) { WorkspaceDivider() }
    }

    private var statusPath: String? {
        if store.section == .explore, !store.browsePath.isEmpty { return store.browsePath }
        return store.status?.last?.root
    }

    private var statusLocation: String {
        if let pending = store.pendingFolderPath { return "Opening " + DiskFormat.locationName(pending) }
        return statusPath.map(DiskFormat.locationName) ?? "Ready to scan"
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
        case .systemActivity: SystemActivityView()
        case .homebrew: BrewView(store: store)
        }
    }
}
