import AppKit
import Combine
import EbbCore
import SwiftUI

struct OverviewView: View {
    private enum DetailsFocus { case open, back }

    private struct ComparisonLoad: Equatable {
        let source: SavedScanSource
        let revision: Int
        let attempt: UUID
    }

    private struct PreviousScanLoad: Equatable {
        let scan: String?
        let ready: Bool
    }

    private struct DashboardLoad: Equatable {
        let snapshot: Meta?
        let revision: Int
    }

    @ObservedObject var store: EbbStore
    @State private var showDetails: Bool
    @State private var presentedSnapshot: Meta?
    @State private var scanNotice: ScanNotice?
    @State private var savedLocationIssue: SavedLocationIssue?
    @State private var scanCommandPending: Bool
    @State private var releasedLoad: DashboardLoad?
    @FocusState private var detailsFocus: DetailsFocus?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(store: EbbStore, showDetails: Bool = false) {
        self.store = store
        _showDetails = State(initialValue: showDetails)
        _scanNotice = State(initialValue: store.liveScan.notice)
        _savedLocationIssue = State(initialValue: store.currentSavedLocationIssue)
        _scanCommandPending = State(initialValue: store.liveScan.command.isPending)
        // A mount with a saved scan starts in Storage, even if its reads are held.
        // A first scan reaches the dashboard through the handoff below.
        _presentedSnapshot = State(initialValue: store.status?.last)
    }

    private var activeReading: StorageDashboardReading? {
        guard let latest = store.status?.last else { return nil }
        if store.client != nil, !store.isOverviewReadyToPresent, releasedLoad != dashboardLoad {
            guard let presentedSnapshot else { return nil }
            if let previous = store.previousDashboard, previous.snapshot == presentedSnapshot {
                return previous
            }
        }
        return StorageDashboardReading(store: store, snapshot: latest)
    }

    private var dashboardLoad: DashboardLoad {
        DashboardLoad(snapshot: store.status?.last, revision: store.resultsRevision)
    }

    private var comparisonLoad: ComparisonLoad? {
        guard store.section == .overview, let last = store.status?.last else { return nil }
        let sizeChanged = store.isOverviewInitialReady && store.comparablePreviousScan(before: last) != nil
        guard showDetails || sizeChanged else { return nil }
        return ComparisonLoad(source: SavedScanSource(store: store), revision: store.resultsRevision,
                              attempt: store.overviewComparisonAttempt)
    }

    var body: some View {
        let reading = activeReading
        return Group {
            if let reading {
                GeometryReader { geometry in
                    dashboard(reading: reading, width: geometry.size.width,
                              workspaceHeight: max(524, StorageWorkspaceLayout.panelHeight(in: geometry.size.height)))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .opacity(showDetails ? 0 : 1)
                    .allowsHitTesting(!showDetails)
                    .disabled(showDetails)
                    .accessibilityHidden(showDetails)
                    .overlay {
                        if showDetails, let latest = store.status?.last {
                            StorageScanDetailsPane(store: store, snapshot: latest, close: closeDetails) {
                                TogglePaneButton(title: "Back to Storage", symbol: "chevron.left", focused: detailsFocus == .back,
                                                 action: closeDetails)
                                    .focused($detailsFocus, equals: .back)
                                    .accessibilityIdentifier("storage.close-scan-details")
                                    .keyboardShortcut(.cancelAction)
                            }
                            .transition(.opacity)
                        }
                    }
                }
            } else {
                ScanWelcomeView(store: store)
            }
        }
        .animation(EbbMotion.fade(reduceMotion: reduceMotion), value: reading != nil)
        .onReceive(store.liveScan.$notice.removeDuplicates()) { scanNotice = $0 }
        .onReceive(store.liveScan.$savedLocationIssue.removeDuplicates()) { savedLocationIssue = $0 }
        .onReceive(store.liveScan.$command.map(\.isPending).removeDuplicates()) {
            scanCommandPending = $0
        }
        .onChange(of: store.status?.last) { latest in
            if latest == nil {
                showDetails = false
                presentedSnapshot = nil
                releasedLoad = nil
            } else if store.client == nil || store.isOverviewReadyToPresent {
                presentedSnapshot = latest
            }
        }
        .onChange(of: store.section) { section in
            if section != .overview {
                showDetails = false
                detailsFocus = nil
                store.previousDashboard = nil
            }
        }
        .onChange(of: store.isOverviewReadyToPresent) { ready in
            if ready, store.status?.last != nil {
                presentedSnapshot = store.status?.last
                store.previousDashboard = nil
            }
        }
        .task(id: PreviousScanLoad(scan: store.status?.last?.id, ready: store.isOverviewInitialReady)) {
            await store.loadPreviousScan()
        }
        .task(id: comparisonLoad) {
            if comparisonLoad != nil { await store.loadOverviewComparison() }
        }
        .task(id: dashboardLoad) { [load = dashboardLoad] in
            guard !Task.isCancelled, dashboardLoad == load, let latest = load.snapshot else { return }
            if store.client == nil || store.isOverviewReadyToPresent {
                presentedSnapshot = latest
                store.previousDashboard = nil
                return
            }
            do { try await Task.sleep(nanoseconds: store.sectionHoldNanoseconds) }
            catch { return }
            guard !Task.isCancelled, dashboardLoad == load else { return }
            releasedLoad = load
            presentedSnapshot = latest
            store.previousDashboard = nil
        }
    }
    private func dashboard(reading: StorageDashboardReading, width: CGFloat, workspaceHeight: CGFloat) -> some View {
        let snapshot = reading.snapshot
        let source = SavedScanSource(client: store.client, scan: snapshot)
        let canOpen = { store.section == .overview && source.owns(store) && store.resultsRevision == reading.revision }
        let current = canOpen()
        let issue = savedLocationIssue.flatMap { $0.root == snapshot.root ? $0 : nil }
        let needsLocationChoice = issue != nil || scanNotice?.needsLocationChoice == true
        let sourceUnavailable = issue != nil || scanNotice?.unavailableLocation == snapshot.root
        let locationRemounted = issue?.failure == .remounted
        let canCheckConnection = issue?.canRecheck == true && store.engineCapabilities.contains("bound-scan-root-v1")
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 24) {
                DashboardScanHeader(snapshot: snapshot, showsSavedScan: !current || showsSavedScan(snapshot, needsLocationChoice: needsLocationChoice),
                                    canChooseLocation: !store.working,
                                    chooseLocation: needsLocationChoice ? { store.showStoragePicker = true } : nil,
                                    retry: canCheckConnection ? SavedLocationRetryButton(live: store.liveScan, recheck: store.recheckSavedLocation) : nil,
                                    rescanRemountedLocation: current && locationRemounted
                                        ? { Task { await store.rescanRemountedLocation() } } : nil,
                                    previous: current ? store.comparablePreviousScan(before: snapshot) : nil,
                                    mainChange: current ? mainChange(in: snapshot) : nil,
                                    openChanges: { if canOpen() { openDetails() } })
                StorageCapacitySummary(disk: reading.disk, snapshot: snapshot, readPhase: reading.capacityPhase, state: store.capacityState) {
                    if canOpen() { store.expandedChart = .capacity }
                }
                    .disabled(!current).frame(width: 440)
            }.frame(height: 72).padding(.top, StorageWorkspaceLayout.bottomInset).padding(.bottom, 20)
            HStack(spacing: 0) {
                DashboardMapView(store: store, snapshot: snapshot, revision: reading.revision, slice: reading.slice, phase: reading.mapPhase, overviewHeight: workspaceHeight)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                WorkspaceDivider(axis: .vertical)
                VStack(spacing: 0) {
                    DashboardCleanupView(store: store, reading: reading, locationUnavailable: sourceUnavailable,
                                         locationRemounted: locationRemounted)
                    WorkspaceDivider().frame(height: 40)
                    AgeChartView(buckets: reading.ageBuckets, readPhase: reading.agesPhase, expand: {
                        if canOpen() { store.expandedChart = .ages }
                    }, showRecentFiles: { if canOpen() { Task { await store.showNewestLargeFiles() } } },
                                 overviewHeight: workspaceHeight - 272, embedded: true)
                        .disabled(!current)
                }.padding(24).frame(width: StorageWorkspaceLayout.inspectorWidth(in: width - 2 * StorageWorkspaceLayout.inset), height: workspaceHeight, alignment: .top)
            }.frame(height: workspaceHeight).modifier(StorageWorkspacePanel())
            HStack {
                TogglePaneButton(title: "What changed since the previous scan", symbol: "chevron.right", focused: detailsFocus == .open) {
                    if canOpen() { openDetails() }
                }
                    .focused($detailsFocus, equals: .open)
                    .accessibilityIdentifier("storage.open-scan-details")
                    .disabled(!current)
                Spacer(minLength: 12)
                if current { retryDetails }
            }.frame(height: StorageWorkspaceLayout.footerHeight)
        }.padding(.horizontal, StorageWorkspaceLayout.inset).padding(.bottom, StorageWorkspaceLayout.bottomInset)
    }

    private func mainChange(in snapshot: Meta) -> String? {
        guard let previous = store.comparablePreviousScan(before: snapshot), let diff = store.latestDiff,
              diff.to.id == snapshot.id, diff.from?.id == previous.id else { return nil }
        let rows = HistoryChangeListing.rows(in: diff, filter: snapshot.scanned > previous.scanned ? .grew : .shrank)
        guard let largest = rows.max(by: { $0.delta.magnitude < $1.delta.magnitude }) else { return nil }
        let prefix = snapshot.root == "/" ? "/" : snapshot.root + "/"
        return largest.path.hasPrefix(prefix) ? String(largest.path.dropFirst(prefix.count)) : URL(fileURLWithPath: largest.path).lastPathComponent
    }

    private func openDetails() {
        let fromKeyboard = detailsFocus == .open || NSApp.currentEvent?.type == .keyDown
        EbbMotion.disclose(reduceMotion: reduceMotion || fromKeyboard) { showDetails = true }
        if fromKeyboard { detailsFocus = .back }
    }

    private func closeDetails() {
        let fromKeyboard = detailsFocus == .back || NSApp.currentEvent?.type == .keyDown
        EbbMotion.disclose(reduceMotion: reduceMotion || fromKeyboard) { showDetails = false }
        if fromKeyboard { detailsFocus = .open }
    }

    private func showsSavedScan(_ snapshot: Meta, needsLocationChoice: Bool) -> Bool {
        needsLocationChoice || store.scanRunning || scanCommandPending || store.status?.last != snapshot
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
