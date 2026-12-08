import AppKit
import EbbCore
import SwiftUI

struct EbbWorkspaceView: View {
    @ObservedObject var store: EbbStore
    @AppStorage("explore.mode") private var browseMode: ExplorerMode = .sunburst
    @State private var savedLocationIssue: SavedLocationIssue?
    @State private var detailTarget: PathDetailTarget?
    @State private var returnDetailFocus: (() -> Void)?
    @State private var detailOpenedByKeyboard = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            WorkspaceNavigation(selection: Binding(get: { store.section }, set: { store.selectSidebarSection($0, browseMode: browseMode) }))
            VStack(spacing: 0) {
                if let warning = store.eventWarning {
                    WorkspaceNotice(message: warning, actionTitle: "Reconnect", actionHelp: "Connect to ebb again. The app starts its own engine when none is running.",
                                    enabled: store.canReconnect) { Task { await store.reconnect() } }
                } else if let version = OutdatedEngine.version(engine: store.status?.version, app: store.appVersion), store.status?.sandboxed != true {
                    WorkspaceNotice(message: OutdatedEngine.message(version: version), actionTitle: "Update service…",
                                    actionHelp: "Review the change before the background service is replaced with this app's version",
                                    enabled: store.reviewPlan == nil) { store.serviceUpdateRequested = true; store.showServiceSettings = true }
                }
                pane
                statusBar
            }
        }.font(EbbTheme.body).foregroundStyle(EbbTheme.ink).background(EbbTheme.paper)
            .buttonStyle(EbbButtonStyle())
            .navigationTitle("ebb")
            .toolbar { WorkspaceToolbar(store: store) }
            .modifier(BrewReviewHost(store: store))
            .background(AppLibraryObservationHost(store: store, freshness: store.appsState.freshness))
            .onDisappear { store.exploreState.cancelDirectoryEntryRead() }
            .onReceive(store.liveScan.$savedLocationIssue) { savedLocationIssue = $0 }
            .onReceive(store.exploreState.$detailTarget.removeDuplicates(), perform: showDetail)
    }

    private var pane: some View {
        let covered = detailTarget != nil
        let exitDetails: (() -> Void)? = covered ? { closeDetail() } : nil
        let dismissNativeCover: @MainActor () -> Void = { closeDetail() }
        return ZStack {
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(store.displayedSection == .duplicates ? nil : EbbMotion.fade(reduceMotion: reduceMotion),
                           value: store.displayedSection)
                .disabled(store.expandedChart != nil)
                .opacity(store.expandedChart == nil ? 1 : 0)
                .animation(store.expandedChart == nil ? EbbMotion.fade(reduceMotion: reduceMotion) : nil, value: store.expandedChart == nil)
                .allowsHitTesting(store.expandedChart == nil)
                .accessibilityHidden(store.expandedChart != nil)
            if let chart = store.expandedChart {
                ExpandedChartPane(store: store, chart: chart, covered: covered)
                    .transition(.asymmetric(insertion: .opacity, removal: .identity))
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(EbbMotion.fade(reduceMotion: reduceMotion), value: store.expandedChart)
            .opacity(covered ? 0 : 1)
            .disabled(covered)
            .allowsHitTesting(!covered)
            .accessibilityHidden(covered)
            .environment(\.browseDetailDismiss, covered ? dismissNativeCover : nil)
            .overlay {
                if let detailTarget {
                    PathDetailView(store: store, target: detailTarget, source: store.section, openedByKeyboard: detailOpenedByKeyboard,
                                   close: closeDetail).id(store.exploreState.detailPresentationID)
                }
            }
            .onExitCommand(perform: exitDetails)
    }

    private func showDetail(_ target: PathDetailTarget?) {
        if target != nil && detailTarget == nil {
            detailOpenedByKeyboard = NSApp.currentEvent?.type == .keyDown
            if let view = store.workspaceWindow?.firstResponder as? NSView,
               view is NativeFileTableView || view is DiskMapNSView || view is OverviewMapItemButton || view is ExploreContentsButton {
                let branch = (view as? DiskMapNSView).flatMap { map in
                    map.hovered.map { map.regions[$0].part.hoverItem }
                }
                let contentsItem = (view as? ExploreContentsButton)?.representedItem
                returnDetailFocus = { [weak view] in
                    guard let view, let window = view.window, !view.isHiddenOrHasHiddenAncestor else { return }
                    window.contentView?.layoutSubtreeIfNeeded()
                    guard (view as? ExploreContentsButton)?.representedItem == contentsItem else { return }
                    guard window.makeFirstResponder(view) else { return }
                    if let map = view as? DiskMapNSView, let branch, let index = map.hoverIndices[branch] {
                        map.highlight(index, animated: false, controlsCursor: false)
                    }
                }
            }
        } else if target == nil {
            returnDetailFocus = nil
        }
        detailTarget = target
    }

    private func closeDetail() {
        guard store.exploreState.detailTarget != nil else { return }
        let restore = returnDetailFocus
        let source = store.section
        store.exploreState.detailTarget = nil
        if let restore {
            // Restore the AppKit responder after SwiftUI uncovers the workspace.
            DispatchQueue.main.async { [weak store] in
                guard let store, store.section == source, store.exploreState.detailTarget == nil,
                      store.reviewPlan == nil else { return }
                restore()
            }
        }
    }

    private var statusBar: some View {
        HStack(spacing: 8) {
            WorkspaceStatusLocation(store: store)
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
            ReviewQueueButton(store: store).fixedSize()
            let paths = store.selectedPaths.count
            let findings = store.selectedFindings.count
            let unavailable = savedLocationIssue.map { $0.root == store.status?.last?.root } ?? false
            let cleanup = store.displayedSection == .findings
            let reviewInPane = detailTarget != nil || store.displayedSection == .explore && store.expandedChart == nil ||
                cleanup && paths == 0 && !unavailable
            if paths + findings > 0 && !reviewInPane {
                selectedAction(paths: paths, findings: findings, unavailable: unavailable)
            } else if let last = store.status?.last {
                Text("\(last.files.formatted()) \(last.files == 1 ? "file" : "files")").font(EbbTheme.caption).fixedSize()
                Circle().fill(EbbTheme.line).frame(width: 3, height: 3)
                StorageFreeSpaceLabel(state: store.capacityState, snapshot: last)
            }
            if store.status?.sandboxed == true { Text("Demo").font(EbbTheme.caption.weight(.semibold)).foregroundStyle(EbbTheme.tide) }
        }.foregroundStyle(EbbTheme.muted).padding(.horizontal, 24).frame(height: 36).buttonStyle(.borderless)
            .overlay(alignment: .top) { WorkspaceDivider() }
    }

    @ViewBuilder private func selectedAction(paths: Int, findings: Int, unavailable: Bool) -> some View {
        let count = paths + findings
        if unavailable && store.displayedSection == .findings {
            Text("\(count.formatted()) selected · Saved scan").font(EbbTheme.caption).monospacedDigit()
        } else if unavailable {
            Button("Choose location…") { store.showStoragePicker = true }
                .font(.system(size: 13, weight: .semibold)).foregroundStyle(EbbTheme.tide)
                .disabled(store.working || store.client == nil)
        } else {
            let browseScope = "\(paths.formatted()) Browse \(paths == 1 ? "item" : "items")"
            let cleanupScope = "\(findings.formatted()) cleanup \(findings == 1 ? "item" : "items")"
            let combined = paths > 0 && findings > 0
            let scope = combined ? browseScope + " · " + cleanupScope : paths > 0 ? browseScope : cleanupScope
            HStack(spacing: 10) {
                if combined {
                    Text(scope).font(EbbTheme.caption).monospacedDigit().lineLimit(1).accessibilityHidden(true)
                }
                Button(store.resumableSelectionReview != nil ? "Resume review…" : combined ? "Remove all \(count.formatted()) selected…" : "Remove \(scope)…") {
                    guard let draft = WorkspaceSelectionReview(store: store, section: store.displayedSection) else { return }
                    Task { await draft.open(in: store) }
                }.font(.system(size: 13, weight: .semibold)).foregroundStyle(EbbTheme.tide)
                    .fixedSize().accessibilityValue(scope).accessibilityIdentifier("workspace.review-selection")
                    .disabled(store.working || store.client == nil || store.reviewPlan != nil ||
                              findings > 0 && !store.canReviewCleanupFindings)
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch store.displayedSection {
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

private struct WorkspaceStatusLocation: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var live: LiveScanState
    @StateObject private var loadingGate = DelayedLoadingGate()

    init(store: EbbStore) { self.store = store; live = store.liveScan }

    var body: some View {
        let activity = live.activityTitle(isRunning: store.scanRunning)
        HStack(spacing: 8) {
            if let activity {
                Text(activity).monospacedDigit().help(activePath ?? "")
            } else if store.brewState.work != nil {
                brewActivityLink(active: true)
            } else if let work = store.backgroundItemsState.work {
                Button(work.title) { store.section = .background }.help("Show the active helper request")
            } else if store.folderDuplicateSearch.isBusy {
                Button("Finding duplicates · " + (store.duplicateSearchPath.map(DiskFormat.locationName) ?? "Selected folder")) { store.section = .duplicates }
                    .help("Show the active folder search")
            } else if store.brewState.hasUnreadResult && store.section != .homebrew && !store.working {
                brewActivityLink(active: false)
            } else {
                Text(statusLocation).help(statusPath ?? "")
            }
            if loadingGate.isVisible || activity != nil {
                ProgressView().controlSize(.mini).frame(width: 12, height: 12).accessibilityHidden(true)
            }
        }.font(.system(size: 12)).lineLimit(1).truncationMode(.middle)
            .onAppear { loadingGate.update(loading: store.loading) }
            .onChange(of: store.loading) { loadingGate.update(loading: $0) }
    }

    private func brewActivityLink(active: Bool) -> some View {
        let state = store.brewState
        let package = state.operationPackage
        let activity = state.packageActivity
        let title = active ? state.statusTitle : state.notice
        let detail = active ? state.statusDetail : state.noticeDetail
        let destination = package.map { "Show Homebrew package \($0.name)" } ?? "Show Homebrew"
        return Button {
            if let package { state.showOperationPackage(package.id) }
            store.section = .homebrew
        } label: {
            if let activity, let package {
                HStack(spacing: 5) {
                    Text(activity.title).fixedSize()
                    Text("·").accessibilityHidden(true)
                    Text(verbatim: package.name).truncationMode(.middle)
                }
                .accessibilityLabel("\(activity.title) · \(package.name)")
            } else {
                Text(title)
            }
        }
        .help("\(destination)\n\(title)\n\(detail)")
    }

    private var activePath: String? {
        if case .starting(_, let root) = live.command { return root }
        return store.status?.scan.root ?? store.status?.defaultRoot
    }

    private var statusPath: String? { store.status?.last?.root }

    private var statusLocation: String {
        if let statusPath {
            let name = DiskFormat.locationName(statusPath)
            return store.displayedSection == .explore ? "Scan location · " + name : name
        }
        if let notice = live.notice { return notice.summary }
        return live.stopped ? "Scan stopped" : "Ready to scan"
    }
}
