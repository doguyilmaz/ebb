import Combine
import EbbCore
import SwiftUI

struct OverviewView: View {
    private struct ComparisonLoad: Equatable {
        let source: SavedScanSource
        let revision: Int
        let attempt: UUID
    }

    @ObservedObject var store: EbbStore
    @State private var showDetails: Bool
    @State private var presentedSnapshot: Meta?
    @State private var scanNotice: ScanNotice?
    @State private var savedLocationIssue: SavedLocationIssue?
    @State private var scanCommandPending: Bool
    @State private var holdExpired = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(store: EbbStore, showDetails: Bool = false) {
        self.store = store
        _showDetails = State(initialValue: showDetails)
        _scanNotice = State(initialValue: store.liveScan.notice)
        _savedLocationIssue = State(initialValue: store.currentSavedLocationIssue)
        _scanCommandPending = State(initialValue: store.liveScan.command.isPending)
        let readyOnMount = store.client == nil || store.isOverviewInitialReady || (!store.loading && !store.scanRunning && store.workspaceRefresh == nil)
        _presentedSnapshot = State(initialValue: readyOnMount ? store.status?.last : nil)
    }

    private var activeSnapshot: Meta? {
        guard let latest = store.status?.last else { return nil }
        if store.client == nil || store.isOverviewInitialReady || holdExpired { return latest }
        return presentedSnapshot
    }

    private var comparisonLoad: ComparisonLoad? {
        guard showDetails, store.section == .overview, let activeSnapshot, activeSnapshot == store.status?.last else { return nil }
        return ComparisonLoad(source: SavedScanSource(store: store), revision: store.resultsRevision,
                              attempt: store.overviewComparisonAttempt)
    }

    var body: some View {
        Group {
            if let snapshot = activeSnapshot {
                GeometryReader { geometry in
                    Group {
                        if showDetails {
                            WorkspaceScrollView { dashboard(snapshot: snapshot, width: geometry.size.width, workspaceHeight: max(524, StorageWorkspaceLayout.panelHeight(in: geometry.size.height))) }
                        } else {
                            dashboard(snapshot: snapshot, width: geometry.size.width, workspaceHeight: max(524, StorageWorkspaceLayout.panelHeight(in: geometry.size.height)))
                        }
                    }
                }
            } else {
                ScanWelcomeView(store: store)
            }
        }
        .animation(EbbMotion.fade(reduceMotion: reduceMotion), value: activeSnapshot?.id)
        .onReceive(store.liveScan.$notice.removeDuplicates()) { scanNotice = $0 }
        .onReceive(store.liveScan.$savedLocationIssue.removeDuplicates()) { savedLocationIssue = $0 }
        .onReceive(store.liveScan.$command.map(\.isPending).removeDuplicates()) {
            scanCommandPending = $0
        }
        .onChange(of: store.status?.last) { latest in
            if latest == nil {
                presentedSnapshot = nil
                holdExpired = false
            } else if store.client == nil || store.isOverviewInitialReady {
                presentedSnapshot = latest
            } else {
                holdExpired = false
            }
        }
        .onChange(of: store.isOverviewInitialReady) { ready in
            if ready, store.status?.last != nil {
                EbbMotion.fade(reduceMotion: reduceMotion) {
                    presentedSnapshot = store.status?.last
                }
            }
        }
        .task(id: comparisonLoad) {
            if comparisonLoad != nil { await store.loadOverviewComparison() }
        }
        .task(id: store.status?.last?.id) {
            guard let latest = store.status?.last else { return }
            if store.client == nil || store.isOverviewInitialReady {
                presentedSnapshot = latest
                return
            }
            do { try await Task.sleep(nanoseconds: 300_000_000) }
            catch { return }
            EbbMotion.fade(reduceMotion: reduceMotion) {
                holdExpired = true
                presentedSnapshot = store.status?.last
            }
        }
    }
    private func dashboard(snapshot: Meta, width: CGFloat, workspaceHeight: CGFloat) -> some View {
        let issue = savedLocationIssue.flatMap { $0.root == snapshot.root ? $0 : nil }
        let needsLocationChoice = issue != nil || scanNotice?.needsLocationChoice == true
        let sourceUnavailable = issue != nil || scanNotice == .locationUnavailable(snapshot.root)
        let canCheckConnection = issue?.canRecheck == true && store.engineCapabilities.contains("bound-scan-root-v1")
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 24) {
                DashboardScanHeader(snapshot: snapshot, showsSavedScan: showsSavedScan(snapshot, needsLocationChoice: needsLocationChoice),
                                    canChooseLocation: !store.working,
                                    chooseLocation: needsLocationChoice ? { store.showStoragePicker = true } : nil,
                                    retry: canCheckConnection ? SavedLocationRetryButton(live: store.liveScan, recheck: store.recheckSavedLocation) : nil)
                let phase = store.overviewPhase(.capacity)
                StorageCapacitySummary(disk: phase == .ready ? store.volume : nil, snapshot: snapshot, readPhase: phase, state: store.capacityState) { store.expandedChart = .capacity }
                    .frame(width: 440)
            }.frame(height: 72).padding(.top, StorageWorkspaceLayout.bottomInset).padding(.bottom, 20)
            HStack(spacing: 0) {
                DashboardMapView(store: store, snapshot: snapshot, overviewHeight: workspaceHeight)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                WorkspaceDivider(axis: .vertical)
                VStack(spacing: 0) {
                    DashboardCleanupView(store: store, snapshot: snapshot, locationUnavailable: sourceUnavailable)
                    WorkspaceDivider().frame(height: 40)
                    AgeChartView(buckets: store.ages?.buckets ?? [], readPhase: store.overviewPhase(.ages), expand: { store.expandedChart = .ages }, overviewHeight: workspaceHeight - 272, embedded: true)
                }.padding(24).frame(width: StorageWorkspaceLayout.inspectorWidth(in: width - 2 * StorageWorkspaceLayout.inset), height: workspaceHeight, alignment: .top)
            }.frame(height: workspaceHeight).modifier(StorageWorkspacePanel())
            DisclosureGroup(isExpanded: Binding(get: { showDetails }, set: { next in EbbMotion.disclose(reduceMotion: reduceMotion) { showDetails = next } })) {
                HStack(alignment: .top, spacing: 18) {
                    DashboardCategoriesView(store: store)
                    EbbCard {
                        HStack {
                            Text("Since the previous scan").font(.system(size: 14, weight: .semibold))
                            Spacer()
                            Button("History") { store.section = .history }.buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
                        }
                        switch store.overviewPhase(.comparison) {
                        case .pending: Text("Comparing scans…").foregroundStyle(EbbTheme.muted)
                        case .failed:
                            HStack {
                                Text("Scan comparison unavailable.").foregroundStyle(EbbTheme.muted)
                                Spacer()
                                Button("Retry comparison", action: store.retryOverviewComparison)
                                    .buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
                            }
                        case .ready:
                            if let diff = store.latestDiff, diff.from != nil {
                                HistoryChanges(diff: diff, open: { path in Task { await store.openFolder(path) } })
                            } else {
                                Text("Scan again to see what grew and what shrank.").foregroundStyle(EbbTheme.muted)
                            }
                        }
                    }
                }.padding(.top, 14)
            } label: {
                Text("More about this scan").font(.system(size: 14, weight: .medium)).foregroundStyle(EbbTheme.muted)
                    .frame(height: StorageWorkspaceLayout.footerHeight)
            }.tint(EbbTheme.tide).overlay(alignment: .topTrailing) {
                retryDetails
            }
        }.padding(.horizontal, StorageWorkspaceLayout.inset).padding(.bottom, StorageWorkspaceLayout.bottomInset)
    }

    private func showsSavedScan(_ snapshot: Meta, needsLocationChoice: Bool) -> Bool {
        needsLocationChoice || store.scanRunning || scanCommandPending || store.status?.last?.id != snapshot.id
    }

    @ViewBuilder private var retryDetails: some View {
        let failed = OverviewReadPart.allCases.filter { $0 != .comparison && store.overviewPhase($0).error != nil }
        if let first = failed.first {
            Button {
                Task { await store.load() }
            } label: {
                Label(failed.count == 1 ? "Retry \(first.label.lowercased())" : "Retry unavailable details", systemImage: "arrow.clockwise")
                    .font(.system(size: 13, weight: .medium))
            }.buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
                .help(failed.map(\.label).joined(separator: ", "))
                .frame(height: StorageWorkspaceLayout.footerHeight)
        }
    }
}
