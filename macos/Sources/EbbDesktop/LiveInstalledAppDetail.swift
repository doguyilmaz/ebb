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
    @State private var fileFilter = AppFileFilter()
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
        case .expired, .refreshFailed: app
        default: phase.displayed?.report.application ?? app
        }
    }
    private var selection: Set<String> { inspection.selected.intersection(phase.displayed?.inventory.removablePaths ?? []) }
    private var selectedBytes: UInt64 { phase.displayed?.inventory.bytes(in: selection) ?? 0 }

    var body: some View {
        AppInspectionDetailSurface(keptReport: evidencePage == nil ? nil : phase.displayed?.report,
                                   evidencePage: evidencePage, isCurrent: phase.ready != nil, onClose: {
            let page = evidencePage
            showEvidence(nil)
            evidenceFocus = page
        }) {
            fileWorkspace
        }.onChange(of: app.path) { _ in showsIdentity = false; evidencePage = nil }
            .onChange(of: phase.displayed == nil) { missing in if missing { evidencePage = nil } }
    }

    private var fileWorkspace: some View {
        VStack(spacing: 0) {
            header
            WorkspaceDivider()
            AppFileFilterBar(filter: $fileFilter, selection: $inspection.selected, inventory: phase.displayed?.inventory, canSelect: phase.ready != nil && !store.working)
            WorkspaceDivider()
            if let displayed = phase.displayed {
                AppFilesFilteredView(inventory: displayed.inventory, selection: $inspection.selected, filter: fileFilter, reveal: store.reveal, selectionEnabled: phase.ready != nil && !store.working)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                AppInspectionPlaceholder(title: placeholderTitle, message: placeholderMessage, showsDetails: { if case .failed = phase { true } else { false } }())
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            WorkspaceDivider()
            footer
        }
    }

    private var header: some View {
        AppDetailHeader(path: app.path, name: displayedApp.name, version: displayedApp.version, bundleID: displayedApp.bundleId,
            iconRevision: app.metadataRevision ?? displayedApp.metadataRevision ?? app.version ?? displayedApp.version) {
            let sizes = AppInspectionStorageSummary(report: phase.displayed?.report)
            VStack(spacing: 7) {
                sizeLine("App", value: sizes.app, color: EbbTheme.tide)
                sizeLine("Data", value: sizes.data, color: EbbTheme.secondary)
            }.frame(width: 148)
                .help("Measured app and related data, including kept files when measured. ≥ means some data is not measured. Your selection is totaled below.")
        } actions: {
            Button("Show in Finder") { store.reveal(app.path) }
            AppUpdateLink(store: store, path: app.path)
            Button("App details") { showsIdentity = true }
                .popover(isPresented: $showsIdentity) { ApplicationIdentityDetails(observation: phase.identity(for: app)) }
            AppBackgroundHelpersButton(store: store, appPath: app.path, appName: displayedApp.name)
            if let ready = phase.ready, !ready.inventory.dataPaths.isEmpty {
                Button("Reset app…") {
                    review(ready, paths: ready.inventory.dataPaths)
                }.disabled(activity.isChecking || running || store.working).help("Keep the app and review its data for removal")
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
                Text(freshnessDetail).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).lineLimit(1).help(freshnessDetail)
            }
            Spacer(minLength: 8)
            if case .refreshFailed(_, let message) = phase { AppInspectionFailureDetails(message: message) }
            if phase.isBusy { Button("Stop") { inspection.cancel() } }
            else { Button("Check again") { store.inspectApplication(app, force: true) }.disabled(store.working || store.client == nil) }
        }
    }

    private func showEvidence(_ page: AppInspectionEvidencePage?) {
        EbbMotion.disclose(reduceMotion: reduceMotion) { evidencePage = page }
    }

    private var footer: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                Text((phase.ready == nil && phase.displayed != nil ? "Previous selection · " : "") + "\(selection.count.formatted()) selected · \(DiskFormat.bytes(selectedBytes))").font(.system(size: 15, weight: .semibold)).monospacedDigit()
                Text(selectionHint)
                    .font(.system(size: 13)).foregroundStyle(EbbTheme.muted).lineLimit(2)
                if let result = phase.displayed, result.keptCount > 0 || !result.report.complete || !result.report.issues.isEmpty {
                    AppInspectionReviewEvidence(result: result, focus: $evidenceFocus) { showEvidence($0) }
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            if running { Button("Quit app") { activity.requestQuit(path: app.path) }.controlSize(.large).disabled(store.working) }
            Button(selection.contains(app.path) || selection.isEmpty ? "Review removal…" : "Review app data…") {
                if let ready = phase.ready { review(ready, paths: selection) }
            }
                .buttonStyle(.borderedProminent).controlSize(.large).tint(EbbTheme.tideFill)
                .disabled(selection.isEmpty || activity.isChecking || running || store.working || phase.ready == nil)
        }.padding(.horizontal, 20).frame(height: AppWorkspaceMetrics.footerHeight).background(EbbTheme.panel)
    }

    private var selectionHint: String {
        let hidden = phase.displayed.map { fileFilter.hiddenSelectionCount(in: $0.inventory, selection: selection) } ?? 0
        let prefix = hidden > 0 ? "\(hidden) selected outside this view · " : ""
        if activity.isChecking { return prefix + "Checking which apps are running…" }
        if running { return prefix + "Quit this app before reviewing removal" }
        if phase.ready == nil { return prefix + "Check files before reviewing removal" }
        if selection.isEmpty { return prefix + "Select files above to review removal" }
        if !selection.contains(app.path) { return prefix + "App stays · selected data moves to Trash" }
        return prefix + (selection.count == 1 ? "App moves to Trash" : "App and selected data move to Trash")
    }

    private var statusColor: Color {
        switch phase {
        case .ready(let ready): ready.report.complete ? EbbTheme.tide : EbbTheme.orange
        case .expired, .failed, .refreshFailed: EbbTheme.orange
        default: EbbTheme.ink
        }
    }

    private var statusSymbol: String {
        switch phase {
        case .ready(let ready): ready.report.complete ? "checkmark.circle" : "exclamationmark.circle"
        case .expired: "clock"
        case .failed, .refreshFailed: "exclamationmark.circle"
        default: "doc.text.magnifyingglass"
        }
    }

    private func review(_ ready: AppInspectionReady, paths: Set<String>) {
        guard !paths.isEmpty, inspection.phase.ready?.id == ready.id, !activity.isChecking, !running else { return }
        Task { await store.plan(PlanRequest(app: app.path, appPaths: paths.sorted(), appInspection: ready.id, source: paths.contains(app.path) ? "native-apps" : "native-app-reset")) }
    }

    private var statusTitle: String {
        switch phase {
        case .idle: "Application files"
        case .checking, .refreshing: "Checking app and related files…"
        case .cancelling: "Stopping check…"
        case .ready(let ready): ready.report.complete ? "Ready to review" : "Partial result"
        case .expired: "Earlier results · check again"
        case .refreshFailed: "Check failed · earlier results"
        case .failed: "Couldn’t check this app"
        }
    }
    private var freshnessDetail: String {
        if let displayed = phase.displayed {
            let date = displayed.receivedAt.formatted(date: .abbreviated, time: .shortened)
            if phase.ready == nil { return "Previous result received " + date }
            return "Result received " + date
        }
        return "Checks this app directly · no disk scan needed"
    }
    private var placeholderTitle: String {
        switch phase { case .checking, .refreshing: "Checking this app"; case .failed: "Check unavailable"; case .cancelling: "Stopping check"; default: "Check this app’s files" }
    }
    private var placeholderMessage: String {
        if case .failed(_, let message) = phase { return message }
        return "The app and its related files appear here. A full disk scan isn’t needed."
    }
}
