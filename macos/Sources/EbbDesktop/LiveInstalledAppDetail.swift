import EbbCore
import SwiftUI

struct LiveInstalledAppDetail: View {
    @ObservedObject var store: EbbStore
    @ObservedObject var activity: AppActivity
    @ObservedObject private var inspection: AppInspectionState
    let app: ApplicationMetadata
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsKept = false
    @State private var showsIdentity = false
    @State private var fileFilter = AppFileFilter()
    @FocusState private var keptButtonFocused: Bool

    init(store: EbbStore, activity: AppActivity, app: ApplicationMetadata) {
        self.store = store; self.activity = activity; self.app = app; inspection = store.appInspection
    }

    private var phase: AppInspectionPhase { inspection.phase.path == app.path ? inspection.phase : .idle }
    private var running: Bool { activity.runningPaths.contains(app.path) }
    private var displayedApp: ApplicationMetadata { if case .expired = phase { return app }; return phase.displayed?.report.application ?? app }
    private var selection: Set<String> { inspection.selected.intersection(phase.displayed?.inventory.removablePaths ?? []) }
    private var selectedBytes: UInt64 { phase.displayed?.inventory.bytes(in: selection) ?? 0 }

    var body: some View {
        AppInspectionDetailSurface(keptReport: showsKept ? phase.displayed?.report : nil, isCurrent: phase.ready != nil, onClose: {
            setKeptVisible(false)
            keptButtonFocused = true
        }) {
            fileWorkspace
        }.onChange(of: app.path) { _ in showsIdentity = false; showsKept = false }
            .onChange(of: phase.displayed == nil) { missing in if missing { showsKept = false } }
    }

    private var fileWorkspace: some View {
        VStack(spacing: 0) {
            header
            Divider()
            AppFileFilterBar(filter: $fileFilter, selection: $inspection.selected, inventory: phase.displayed?.inventory, canSelect: phase.ready != nil && !store.working)
            Divider().opacity(0.35)
            if let displayed = phase.displayed {
                AppFilesFilteredView(inventory: displayed.inventory, selection: $inspection.selected, filter: fileFilter, reveal: store.reveal, selectionEnabled: phase.ready != nil && !store.working)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                AppInspectionPlaceholder(title: placeholderTitle, message: placeholderMessage, showsDetails: { if case .failed = phase { true } else { false } }())
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider()
            footer
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 16) {
                InstalledAppIcon(path: app.path, name: displayedApp.name, size: 54, revision: app.metadataRevision ?? displayedApp.metadataRevision ?? app.version ?? displayedApp.version)
                VStack(alignment: .leading, spacing: 6) {
                    Text(displayedApp.name).font(.system(size: 20, weight: .semibold)).lineLimit(2).help(displayedApp.name)
                    Text(displayedApp.version.map { "Version " + $0 } ?? "Application").font(.system(size: 13)).foregroundStyle(EbbTheme.muted).lineLimit(1).help(displayedApp.bundleId)
                }.frame(maxWidth: .infinity, alignment: .leading).frame(height: 72)
                let sizes = AppInspectionStorageSummary(report: phase.displayed?.report)
                VStack(spacing: 9) {
                    sizeLine("App", value: sizes.app, color: EbbTheme.blue)
                    sizeLine("Data", value: sizes.data, color: EbbTheme.violet)
                }.frame(width: 148)
                    .help("Measured app and related data, including kept files when measured. ≥ means some data is not measured. Your selection is totaled below.")
            }
            HStack(spacing: 14) {
                Button("Show in Finder") { store.reveal(app.path) }
                AppUpdateLink(store: store, path: app.path)
                Button("App details") { showsIdentity = true }.buttonStyle(.borderless)
                    .popover(isPresented: $showsIdentity) { ApplicationIdentityDetails(observation: phase.identity(for: app)) }
                AppBackgroundHelpersButton(store: store, appPath: app.path, appName: displayedApp.name)
                if let ready = phase.ready, !ready.inventory.dataPaths.isEmpty {
                    Button("Reset app…") { inspection.selected = ready.inventory.dataPaths; review(ready) }
                        .disabled(running || store.working).help("Keep the app and review its data for removal")
                }
                if app.systemProtected == true { Label("macOS app · kept", systemImage: "lock").foregroundStyle(EbbTheme.muted) }
                Spacer(minLength: 0)
            }.font(.system(size: 13)).frame(height: 22)
            statusLine
        }.padding(.horizontal, AppWorkspaceMetrics.inset).frame(height: AppWorkspaceMetrics.profileHeight)
            .background(EbbTheme.panel.opacity(0.5))
    }

    private func sizeLine(_ title: String, value: String, color: Color) -> some View {
        HStack(spacing: 8) {
            Circle().fill(color).frame(width: 5, height: 5).accessibilityHidden(true)
            Text(title).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
            Spacer(minLength: 2)
            Text(value).font(EbbTheme.number(17)).monospacedDigit().fixedSize()
        }.accessibilityElement(children: .combine)
    }

    private var statusLine: some View {
        HStack(spacing: 10) {
            ZStack {
                Image(systemName: statusSymbol).foregroundStyle(statusColor).opacity(phase.isBusy ? 0 : 1)
                if phase.isBusy { ProgressView().controlSize(.small) }
            }.frame(width: 18, height: 18).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(statusTitle).font(.system(size: 14, weight: .medium)).foregroundStyle(statusColor).lineLimit(1)
                Text(freshnessDetail).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).lineLimit(1).help(freshnessDetail)
            }
            if let displayed = phase.displayed {
                let kept = displayed.report.locations.filter { !$0.canSelectForRemoval }
                if !kept.isEmpty || !displayed.report.issues.isEmpty {
                    Button(kept.isEmpty ? "Review notes" : "\(kept.count) kept") { setKeptVisible(true) }
                        .buttonStyle(.borderless).foregroundStyle(EbbTheme.secondary).focused($keptButtonFocused)
                }
            }
            Spacer(minLength: 8)
            if phase.isBusy { Button("Stop") { inspection.cancel() } }
            else { Button("Check again") { store.inspectApplication(app, force: true) }.disabled(store.working || store.client == nil) }
        }.frame(height: 38)
    }

    private func setKeptVisible(_ visible: Bool) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.12)) { showsKept = visible }
    }

    private var footer: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                Text((phase.ready == nil && phase.displayed != nil ? "Previous selection · " : "") + "\(selection.count.formatted()) selected · \(DiskFormat.bytes(selectedBytes))").font(.system(size: 15, weight: .semibold)).monospacedDigit()
                Text(selectionHint)
                    .font(.system(size: 13)).foregroundStyle(EbbTheme.muted).lineLimit(2)
            }.frame(maxWidth: .infinity, alignment: .leading)
            if running { Button("Quit app") { activity.requestQuit(path: app.path) }.disabled(store.working) }
            Button(selection.contains(app.path) || selection.isEmpty ? "Review removal…" : "Review app data…") { if let ready = phase.ready { review(ready) } }
                .buttonStyle(.borderedProminent).controlSize(.large).tint(EbbTheme.green)
                .disabled(selection.isEmpty || running || store.working || phase.ready == nil)
        }.padding(.horizontal, 20).frame(height: AppWorkspaceMetrics.footerHeight).background(EbbTheme.panel)
    }

    private var selectionHint: String {
        let hidden = phase.displayed.map { fileFilter.hiddenSelectionCount(in: $0.inventory, selection: selection) } ?? 0
        let prefix = hidden > 0 ? "\(hidden) selected outside this view · " : ""
        let hint = running ? "Quit this app before reviewing removal" : phase.ready == nil ? "Check files before reviewing removal" : selection.isEmpty ? "Select files above to review removal" : selection.contains(app.path) ? "Move to Trash · you can put items back" : "App stays · selected data moves to Trash"
        return prefix + hint
    }

    private var statusColor: Color {
        switch phase {
        case .ready(let ready): ready.report.complete ? EbbTheme.tide : EbbTheme.orange
        case .expired, .failed: EbbTheme.orange
        default: EbbTheme.ink
        }
    }

    private var statusSymbol: String {
        switch phase {
        case .ready(let ready): ready.report.complete ? "checkmark.circle" : "exclamationmark.circle"
        case .expired: "clock"
        case .failed: "exclamationmark.circle"
        default: "doc.text.magnifyingglass"
        }
    }

    private func review(_ ready: AppInspectionReady) {
        let paths = inspection.selected.intersection(ready.inventory.removablePaths)
        Task { await store.plan(PlanRequest(app: app.path, appPaths: paths.sorted(), appInspection: ready.id, source: paths.contains(app.path) ? "native-apps" : "native-app-reset")) }
    }

    private var statusTitle: String {
        switch phase {
        case .idle: "Application files"
        case .checking, .refreshing: "Checking app and related files…"
        case .cancelling: "Stopping check…"
        case .ready(let ready): ready.report.complete ? "Ready to review" : "Partial check · review notes"
        case .expired: "Earlier results · check again"
        case .failed: "Couldn’t check this app"
        }
    }
    private var freshnessDetail: String {
        if let displayed = phase.displayed {
            let date = displayed.receivedAt.formatted(date: .abbreviated, time: .shortened)
            if case .refreshing = phase { return "Previous result received " + date }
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
