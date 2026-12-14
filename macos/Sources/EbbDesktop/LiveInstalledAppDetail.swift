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
        inspection.presenceSelection == nil && FilePathKey.matches(inspection.phase.path, app.path) ? inspection.phase.asOf(.now) : .idle
    }
    private var running: Bool { activity.runningPaths.contains(app.path) }
    private var displayedApp: ApplicationMetadata {
        switch phase {
        case .expired, .refreshFailed, .cancelling, .stopped: app
        default: phase.displayed?.report.application ?? app
        }
    }
    private var selection: Set<String> { inspection.selected.intersection(phase.displayed?.inventory.removablePaths ?? []) }
    private var canChooseFiles: Bool {
        phase.ready != nil && !store.working && store.client != nil && store.reviewPlan == nil
    }

    private var canRecheck: Bool {
        store.canInspectApplication && store.ownsAppLibraryEntry(.live(app)) && !phase.isBusy
    }

    var body: some View {
        AppInspectionDetailSurface(keptReport: evidencePage == nil ? nil : phase.displayed?.report,
                                   evidencePage: evidencePage, clearedSelections: phase.displayed?.clearedSelections ?? [],
                                   isCurrent: phase.ready != nil, onClose: {
            let page = evidencePage
            showEvidence(nil)
            evidenceFocus = page
        }) {
            AppFileEvidenceWorkspace(inventory: phase.displayed?.inventory, isCurrent: phase.ready != nil,
                draft: canChooseFiles ? .init(selected: selection, change: changeEvidenceSelection) : nil,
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
            refresh: canRecheck ? {
                guard canRecheck,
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
        let checkID = phase.ready?.id
        let selection = self.selection
        return VStack(spacing: 0) {
            header(openHelpers: openHelpers)
            WorkspaceDivider()
            AppFileFilterBar(filter: $fileNavigation.filter, selection: selection, inventory: phase.displayed?.inventory, canSelect: canChooseFiles) { preset in
                guard canChooseFiles, store.ownsAppLibraryEntry(.live(app)), let ready = phase.ready,
                      ready.id == checkID, ready.expires > Date(), app.matchesInspection(of: ready.report.application) else { return }
                inspection.selected = preset?.paths(in: ready.inventory) ?? []
            }
            WorkspaceDivider()
            if let displayed = phase.displayed {
                AppFilesFilteredView(inventory: displayed.inventory, selection: inspection.selectionBinding(for: displayed.id) {
                    canChooseFiles && store.ownsAppLibraryEntry(.live(app))
                }, filter: fileNavigation.filter,
                                     reveal: store.reveal, selectionEnabled: canChooseFiles, covered: covered, inspect: inspect)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                AppInspectionPlaceholder(title: placeholderTitle, message: placeholderMessage, showsDetails: { if case .failed = phase { true } else { false } }())
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            WorkspaceDivider()
            footer(selection: selection)
        }
    }

    private func header(openHelpers: @escaping () -> Void) -> some View {
        AppDetailHeader(path: app.path, name: displayedApp.name, version: displayedApp.version, bundleID: displayedApp.bundleId,
            iconRevision: app.metadataRevision ?? displayedApp.metadataRevision ?? app.version ?? displayedApp.version,
            installationHint: store.appsState.listing.installationHint(for: app.path)) {
            let result = phase.displayed
            AppDetailStorage(appLabel: result?.report.steamShortcut == nil ? "Application" : "Shortcut",
                             app: result?.storage.app ?? "—", data: result?.storage.data ?? "—")
        } actions: {
            Button("Show in Finder") { store.reveal(app.path) }
            AppUpdateLink(store: store, path: app.path)
            Button("App details") { showsIdentity = true }
                .popover(isPresented: $showsIdentity) {
                    ApplicationIdentityDetails(observation: phase.identity(for: app), isDemo: store.status?.sandboxed == true)
                }
            AppBackgroundHelpersButton(open: openHelpers)
            if let ready = phase.ready, !ready.inventory.resetPaths.isEmpty {
                Button("Review reset…") {
                    review(ready, paths: ready.inventory.resetPaths)
                }.disabled(activity.isChecking || running || !canChooseFiles)
                    .help("Review app settings and data. The app, helpers, browser connections and recent document history stay in place.")
            }
            if app.systemProtected == true { Label("macOS app · kept", systemImage: "lock").foregroundStyle(EbbTheme.muted) }
        } status: {
            statusLine
        }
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
                else {
                    Button("Check again") {
                        if canRecheck { store.inspectApplication(app, force: true) }
                    }.disabled(!canRecheck)
                }
            }.frame(width: 112, alignment: .trailing)
        }
    }

    private func showEvidence(_ page: AppInspectionEvidencePage?) {
        EbbMotion.disclose(reduceMotion: reduceMotion) { evidencePage = page }
    }

    private func footer(selection: Set<String>) -> some View {
        let selectedBytes = phase.displayed?.inventory.measuredBytes(in: selection)
        let emptyReview = phase.ready?.emptyReviewMessage != nil
        let hidden = phase.displayed.map { fileNavigation.filter.hiddenSelectionCount(in: $0.inventory, selection: selection) } ?? 0
        return AppRemovalDecisionBar(title: selectionIntent(selection), blocked: emptyReview || activity.isChecking || running || phase.ready == nil,
            includesApp: selection.contains(app.path), selectedCount: selection.count, bytes: selectedBytes,
            selectionLink: fileNavigation.selectionLink(hiddenCount: hidden), toggleSelection: { fileNavigation.toggleSelectionView() },
            previous: phase.ready == nil && phase.displayed != nil,
            reviewEnabled: !selection.isEmpty && !activity.isChecking && !running && canChooseFiles,
            review: { if let ready = phase.ready, self.selection == selection { review(ready, paths: selection) } }) {
            if running && !emptyReview { Button("Quit app") { activity.requestQuit(path: app.path) }.controlSize(.large).disabled(store.working) }
        } evidence: {
            if let result = phase.displayed {
                HStack(spacing: 12) {
                    if phase.ready != nil, !selection.isEmpty, !running {
                        AppUncheckedCount(inventory: result.inventory, selection: selection)
                    }
                    if result.keptCount > 0 || !result.report.complete || !result.report.issues.isEmpty {
                        AppInspectionReviewEvidence(result: result, focus: $evidenceFocus) { showEvidence($0) }
                    }
                }
            }
        }
    }

    private func selectionIntent(_ selection: Set<String>) -> String {
        if let empty = phase.ready?.emptyReviewMessage { return empty }
        if activity.isChecking { return "Checking which apps are running…" }
        if running { return "Quit this app before reviewing removal" }
        if case .refreshing = phase { return selection.isEmpty ? "Checking which files can be reviewed" : "Rechecking your selection" }
        if case .checking = phase { return "Checking which files can be reviewed" }
        if phase.ready == nil { return "Check files before reviewing removal" }
        if selection.isEmpty { return "Select files to review" }
        if !selection.contains(app.path) {
            if phase.ready?.report.applicationMissing == true { return "Selected leftovers to Trash" }
            if let inventory = phase.ready?.inventory, selection.isSubset(of: inventory.cachePaths) {
                return "Clear caches · keep app and settings"
            }
            return "Keep app · selected data to Trash"
        }
        if phase.ready?.report.steamShortcut != nil {
            return selection.count == 1 ? "Steam shortcut to Trash" : "Shortcut and selected data to Trash"
        }
        return selection.count == 1 ? "App to Trash · keep related files" : "Move app and selected data to Trash"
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
        guard canChooseFiles, !paths.isEmpty, let owner = store.client, inspection.phase.ready?.id == ready.id, !activity.isChecking, !running else { return }
        let request = PlanRequest(app: app.path, appPaths: paths.sorted(), appInspection: ready.id, source: paths.contains(app.path) ? "native-apps" : "native-app-reset")
        Task {
            guard store.client === owner, canChooseFiles, phase.ready?.id == ready.id, !activity.isChecking, !running else { return }
            await store.plan(request, appEntry: .live(app))
        }
    }

    private var statusTitle: String {
        switch phase {
        case .idle: "Application files"
        case .checking, .refreshing: "Checking app and related files…"
        case .cancelling: "Stopping check…"
        case .stopped(_, let previous, let confirmation): confirmation.title(hasEarlierCheck: previous != nil)
        case .ready(let ready): ready.libraryStatus
        case .expired: "Earlier results · check again"
        case .refreshFailed: "Check failed · earlier results"
        case .failed: "Couldn’t check this app"
        case .catalogueChanged: "App changed since it was listed"
        }
    }
    private var freshnessDetail: String {
        if case .catalogueChanged = phase { return "Refresh to check the app now at this location." }
        if let displayed = phase.displayed {
            return displayed.timeLabel(current: phase.ready != nil)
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
