import EbbCore
import SwiftUI

struct LiveInstalledAppDetail: View {
    @ObservedObject var store: EbbStore
    @ObservedObject var activity: AppActivity
    @ObservedObject private var inspection: AppInspectionState
    let app: ApplicationMetadata
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var evidencePage: AppInspectionEvidencePage?
    @State private var showsIdentity = false
    @State private var fileNavigation = AppFileFilterNavigation()
    @FocusState private var evidenceFocus: AppInspectionEvidencePage?

    init(store: EbbStore, activity: AppActivity, app: ApplicationMetadata) {
        self.store = store; self.activity = activity; self.app = app; inspection = store.appInspection
    }

    private var phase: AppInspectionPhase {
        inspection.presenceSelection == nil && inspection.phase.path == app.path ? inspection.phase : .idle
    }
    private var running: Bool { activity.runningPaths.contains(app.path) }
    private var displayedApp: ApplicationMetadata {
        switch phase {
        case .expired, .refreshFailed, .cancelling, .stopped: app
        default: phase.displayed?.report.application ?? app
        }
    }
    private var selection: Set<String> { inspection.selected.intersection(phase.displayed?.inventory.removablePaths ?? []) }
    private var selectedBytes: UInt64 { phase.displayed?.inventory.bytes(in: selection) ?? 0 }

    var body: some View {
        AppInspectionDetailSurface(keptReport: evidencePage == nil ? nil : phase.displayed?.report,
                                   evidencePage: evidencePage, clearedSelections: phase.displayed?.clearedSelections ?? [],
                                   isCurrent: phase.ready != nil, onClose: {
            let page = evidencePage
            showEvidence(nil)
            evidenceFocus = page
        }) {
            AppFileEvidenceWorkspace(inventory: phase.displayed?.inventory, isCurrent: phase.ready != nil && !store.working && store.client != nil,
                draft: .init(selected: selection, change: changeEvidenceSelection),
                helpers: .init(store: store, appPath: app.path, appName: displayedApp.name), check: evidenceCheck, files: fileWorkspace)
        }.onChange(of: app) { _ in
            showsIdentity = false
            evidencePage = nil
            fileNavigation = AppFileFilterNavigation()
        }
            .onChange(of: phase.displayed == nil) { missing in if missing { evidencePage = nil } }
            .onChange(of: phase.displayed?.selectionChangeNotice == nil) { missing in
                if missing, evidencePage == .selectionChanges { showEvidence(nil) }
            }
    }

    private var evidenceCheck: AppFileEvidenceCheck? {
        guard let displayed = phase.displayed else { return nil }
        return AppFileEvidenceCheck(result: displayed, isCurrent: phase.ready != nil, isChecking: phase.isBusy,
            refresh: store.canInspectApplication && !phase.isBusy ? {
                guard store.ownsAppLibraryEntry(.live(app)), store.canInspectApplication, !phase.isBusy,
                      phase.displayed?.id == displayed.id else { return false }
                store.inspectApplication(app, force: true)
                return true
            } : nil,
            stop: phase.canStop ? {
                guard store.ownsAppLibraryEntry(.live(app)), phase.displayed?.id == displayed.id,
                      phase.canStop else { return }
                inspection.stopCheck()
            } : nil, failureDetails: phase.failureDetails, showChanges: { showEvidence(.selectionChanges) })
    }

    private func changeEvidenceSelection(_ node: AppFileNode, _ included: Bool) {
        guard !store.working, store.reviewPlan == nil, store.client != nil, store.ownsAppLibraryEntry(.live(app)),
              let ready = phase.ready, ready.expires > Date(), app.matchesInspection(of: ready.report.application),
              let next = ready.inventory.changingSelection(inspection.selected, file: node, included: included) else { return }
        inspection.selected = next
    }

    private func fileWorkspace(covered: Bool, inspect: @escaping (AppFileEvidenceRoute) -> Void, openHelpers: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            header(openHelpers: openHelpers)
            WorkspaceDivider()
            AppFileFilterBar(filter: $fileNavigation.filter, selection: $inspection.selected, inventory: phase.displayed?.inventory, canSelect: phase.ready != nil && !store.working)
            WorkspaceDivider()
            if let displayed = phase.displayed {
                AppFilesFilteredView(inventory: displayed.inventory, selection: $inspection.selected, filter: fileNavigation.filter,
                                     reveal: store.reveal, selectionEnabled: phase.ready != nil && !store.working, covered: covered, inspect: inspect)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                AppInspectionPlaceholder(title: placeholderTitle, message: placeholderMessage, showsDetails: { if case .failed = phase { true } else { false } }())
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            WorkspaceDivider()
            footer
        }
    }

    private func header(openHelpers: @escaping () -> Void) -> some View {
        AppDetailHeader(path: app.path, name: displayedApp.name, version: displayedApp.version, bundleID: displayedApp.bundleId,
            iconRevision: app.metadataRevision ?? displayedApp.metadataRevision ?? app.version ?? displayedApp.version,
            installationHint: store.appsState.listing.installationHint(for: app.path)) {
            let sizes = AppInspectionStorageSummary(report: phase.displayed?.report)
            VStack(spacing: 7) {
                sizeLine(phase.displayed?.report.steamShortcut == nil ? "App" : "Shortcut", value: sizes.app, color: EbbTheme.tide)
                sizeLine("Data", value: sizes.data, color: EbbTheme.secondary)
            }.frame(width: 148)
                .help("Measured app and related data, including kept files when measured. ≥ means some data is not measured. Your selection is totaled below.")
        } actions: {
            Button("Show in Finder") { store.reveal(app.path) }
            AppUpdateLink(store: store, path: app.path)
            Button("App details") { showsIdentity = true }
                .popover(isPresented: $showsIdentity) {
                    ApplicationIdentityDetails(observation: phase.identity(for: app), isDemo: store.status?.sandboxed == true)
                }
            AppBackgroundHelpersButton(open: openHelpers)
            if let ready = phase.ready, !ready.inventory.resetPaths.isEmpty {
                Button("Reset app…") {
                    review(ready, paths: ready.inventory.resetPaths)
                }.disabled(activity.isChecking || running || store.working)
                    .help("Review app settings and data. The app, helpers, browser connections and recent document history stay in place.")
            }
            if app.systemProtected == true { Label("macOS app · kept", systemImage: "lock").foregroundStyle(EbbTheme.muted) }
        } status: {
            statusLine
        }
    }

    private func sizeLine(_ title: String, value: String, color: Color) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            HStack(spacing: 8) {
                Circle().fill(color).frame(width: 5, height: 5).accessibilityHidden(true)
                Text(title).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
            }
            Spacer(minLength: 2)
            Text(value).font(EbbTheme.heading.weight(.medium)).monospacedDigit().fixedSize()
        }.accessibilityElement(children: .combine)
    }

    private var statusLine: some View {
        HStack(spacing: 10) {
            ZStack {
                Image(systemName: statusSymbol).foregroundStyle(statusColor).opacity(phase.isBusy ? 0 : 1)
                if phase.isBusy { ProgressView().controlSize(.small) }
            }.frame(width: 18, height: 18).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(statusTitle).font(.system(size: 14, weight: .medium)).foregroundStyle(statusColor).lineLimit(1)
                HStack(spacing: 10) {
                    if let notice = phase.displayed?.selectionChangeNotice {
                        AppSelectionChangesLink(title: notice, focus: $evidenceFocus) { showEvidence(.selectionChanges) }
                    }
                    Text(freshnessDetail).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).lineLimit(1).help(freshnessDetail)
                }
            }
            Spacer(minLength: 8)
            if let message = phase.failureDetails { AppInspectionFailureDetails(message: message) }
            Group {
                if phase.isBusy { Button("Stop") { inspection.stopCheck() }.disabled(!phase.canStop) }
                else if case .catalogueChanged = phase {
                    Button("Refresh library") { Task { await store.load(force: true) } }
                        .disabled(store.loading || store.working || store.client == nil)
                }
                else { Button("Check again") { store.inspectApplication(app, force: true) }.disabled(store.working || store.client == nil) }
            }.frame(width: 112, alignment: .trailing)
        }
    }

    private func showEvidence(_ page: AppInspectionEvidencePage?) {
        EbbMotion.disclose(reduceMotion: reduceMotion) { evidencePage = page }
    }

    private var footer: some View {
        let hidden = phase.displayed.map { fileNavigation.filter.hiddenSelectionCount(in: $0.inventory, selection: selection) } ?? 0
        return AppRemovalDecisionBar(title: selectionIntent, blocked: activity.isChecking || running || phase.ready == nil,
            includesApp: selection.contains(app.path), selectedCount: selection.count, bytes: selectedBytes,
            selectionLink: fileNavigation.selectionLink(hiddenCount: hidden), toggleSelection: { fileNavigation.toggleSelectionView() },
            previous: phase.ready == nil && phase.displayed != nil,
            reviewEnabled: !selection.isEmpty && !activity.isChecking && !running && !store.working && phase.ready != nil && store.client != nil,
            review: { if let ready = phase.ready { review(ready, paths: selection) } }) {
            if running { Button("Quit app") { activity.requestQuit(path: app.path) }.controlSize(.large).disabled(store.working) }
        } evidence: {
            if let result = phase.displayed, result.keptCount > 0 || !result.report.complete || !result.report.issues.isEmpty {
                AppInspectionReviewEvidence(result: result, focus: $evidenceFocus) { showEvidence($0) }
            }
        }
    }

    private var selectionIntent: String {
        if activity.isChecking { return "Checking which apps are running…" }
        if running { return "Quit this app before reviewing removal" }
        if phase.ready == nil { return "Check files before reviewing removal" }
        if selection.isEmpty { return "Select files to review" }
        if !selection.contains(app.path) { return "App stays · selected data to Trash" }
        if phase.ready?.report.steamShortcut != nil {
            return selection.count == 1 ? "Steam shortcut to Trash" : "Shortcut and selected data to Trash"
        }
        return selection.count == 1 ? "App to Trash" : "App and selected data to Trash"
    }

    private var statusColor: Color {
        switch phase {
        case .ready(let ready): ready.report.complete ? EbbTheme.tide : EbbTheme.orange
        case .expired, .failed, .refreshFailed, .catalogueChanged: EbbTheme.orange
        case .stopped(_, _, .unconfirmed): EbbTheme.orange
        default: EbbTheme.ink
        }
    }

    private var statusSymbol: String {
        switch phase {
        case .ready(let ready): ready.report.complete ? "checkmark.circle" : "exclamationmark.circle"
        case .expired: "clock"
        case .failed, .refreshFailed, .catalogueChanged: "exclamationmark.circle"
        case .stopped(_, _, .confirmed): "stop.circle"
        case .stopped(_, _, .unconfirmed): "exclamationmark.circle"
        default: "doc.text.magnifyingglass"
        }
    }

    private func review(_ ready: AppInspectionReady, paths: Set<String>) {
        guard !paths.isEmpty, let owner = store.client, inspection.phase.ready?.id == ready.id, !activity.isChecking, !running else { return }
        let request = PlanRequest(app: app.path, appPaths: paths.sorted(), appInspection: ready.id, source: paths.contains(app.path) ? "native-apps" : "native-app-reset")
        Task {
            guard store.client === owner, !activity.isChecking, !running else { return }
            await store.plan(request, appEntry: .live(app))
        }
    }

    private var statusTitle: String {
        switch phase {
        case .idle: "Application files"
        case .checking, .refreshing: "Checking app and related files…"
        case .cancelling: "Stopping check…"
        case .stopped(_, let previous, let confirmation): confirmation.title(hasEarlierCheck: previous != nil)
        case .ready(let ready): ready.report.complete ? "Ready to review" : "Partial result"
        case .expired: "Earlier results · check again"
        case .refreshFailed: "Check failed · earlier results"
        case .failed: "Couldn’t check this app"
        case .catalogueChanged: "App changed since it was listed"
        }
    }
    private var freshnessDetail: String {
        if case .catalogueChanged = phase { return "Refresh to check the app now at this location." }
        if let displayed = phase.displayed {
            let date = displayed.receivedAt.formatted(date: .abbreviated, time: .shortened)
            if phase.ready == nil { return "Previous check · " + date }
            return "Last check · " + date
        }
        return "Checks this app directly · no disk scan needed"
    }
    private var placeholderTitle: String {
        switch phase { case .checking, .refreshing: "Checking this app"; case .failed: "Check unavailable"; case .catalogueChanged: "Refresh the app library"; case .cancelling: "Stopping check"; default: "Check this app’s files" }
    }
    private var placeholderMessage: String {
        if case .failed(_, let message) = phase { return message }
        if case .catalogueChanged = phase { return "The app at this location changed during the check. Refresh to see its current files." }
        if case .stopped = phase { return "Use Check again when you’re ready to check these files." }
        return "The app and its related files appear here. A full disk scan isn’t needed."
    }
}
