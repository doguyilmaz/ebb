import EbbCore
import SwiftUI

struct LiveInstalledAppDetail: View {
    @ObservedObject var store: EbbStore
    @ObservedObject var activity: AppActivity
    @ObservedObject private var inspection: AppInspectionState
    let app: ApplicationMetadata
    @State private var showsKept = false
    @State private var showsIdentity = false

    init(store: EbbStore, activity: AppActivity, app: ApplicationMetadata) {
        self.store = store; self.activity = activity; self.app = app; inspection = store.appInspection
    }

    private var phase: AppInspectionPhase { inspection.phase.path == app.path ? inspection.phase : .idle }
    private var running: Bool { activity.runningPaths.contains(app.path) }
    private var displayedApp: ApplicationMetadata { if case .expired = phase { return app }; return phase.displayed?.report.application ?? app }
    private var selection: Set<String> { inspection.selected.intersection(phase.ready?.inventory.removablePaths ?? []) }
    private var selectedBytes: UInt64 { phase.ready?.inventory.bytes(in: selection) ?? 0 }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            statusLine
            Divider().opacity(0.5)
            if let displayed = phase.displayed {
                AppFilesOutline(inventory: displayed.inventory, selection: $inspection.selected, reveal: store.reveal, selectionEnabled: phase.ready != nil && !store.working)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                AppInspectionPlaceholder(title: placeholderTitle, message: placeholderMessage, showsDetails: { if case .failed = phase { true } else { false } }())
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider()
            footer
        }.onChange(of: app.path) { _ in showsIdentity = false; showsKept = false }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 16) {
                InstalledAppIcon(path: app.path, name: displayedApp.name, size: 54, revision: app.metadataRevision ?? displayedApp.metadataRevision ?? app.version ?? displayedApp.version)
                VStack(alignment: .leading, spacing: 6) {
                    Text(displayedApp.name).font(.system(size: 20, weight: .semibold)).lineLimit(2).help(displayedApp.name)
                    Text(displayedApp.version.map { "Version " + $0 } ?? "Application").font(.system(size: 13)).foregroundStyle(EbbTheme.muted).lineLimit(1).help(displayedApp.bundleId)
                }.frame(maxWidth: .infinity, alignment: .leading).frame(height: 70)
                VStack(alignment: .trailing, spacing: 5) {
                    Text(phase.displayed.map { DiskFormat.bytes($0.inventory.bytes(in: $0.inventory.removablePaths)) } ?? "—")
                        .font(EbbTheme.number(24)).monospacedDigit().fixedSize()
                    Text(phase.displayed == nil ? "Not checked" : phase.ready == nil ? "Earlier check" : "Reviewable files").font(.system(size: 12)).foregroundStyle(EbbTheme.muted)
                }
            }
            HStack(spacing: 14) {
                Button("Show in Finder") { store.reveal(app.path) }
                AppUpdateLink(store: store, path: app.path)
                Button("App details") { showsIdentity = true }.buttonStyle(.borderless)
                    .popover(isPresented: $showsIdentity) { ApplicationIdentityDetails(observation: phase.identity(for: app)) }
                if let ready = phase.ready, !ready.inventory.dataPaths.isEmpty {
                    Button("Reset app…") { inspection.selected = ready.inventory.dataPaths; review(ready) }
                        .disabled(running || store.working).help("Keep the app and review its data for removal")
                }
                if app.systemProtected == true { Label("macOS app · kept", systemImage: "lock").foregroundStyle(EbbTheme.muted) }
                Spacer(minLength: 0)
            }.font(.system(size: 13)).frame(height: 22)
        }.padding(22)
    }

    private var statusLine: some View {
        HStack(spacing: 10) {
            if phase.isBusy { ProgressView().controlSize(.small).frame(width: 14, height: 14) }
            Text(statusTitle).font(.system(size: 14, weight: .medium)).lineLimit(1)
            if let displayed = phase.displayed {
                let kept = displayed.report.locations.filter { !$0.canSelectForRemoval }
                if !kept.isEmpty || !displayed.report.issues.isEmpty {
                    Button("\(kept.count) kept") { showsKept = true }.buttonStyle(.borderless).foregroundStyle(EbbTheme.secondary)
                        .popover(isPresented: $showsKept) { AppInspectionKeptFiles(report: displayed.report) }
                }
            }
            Spacer(minLength: 8)
            if phase.isBusy { Button("Stop") { inspection.cancel() } }
            else { Button("Check again") { store.inspectApplication(app, force: true) }.disabled(store.working || store.client == nil) }
            if let ready = phase.ready, !ready.inventory.removablePaths.isEmpty {
                Menu("Select…") {
                    Button("App and related files") { inspection.selected = ready.inventory.removablePaths }
                    Button("App data only — keep the app") { inspection.selected = ready.inventory.dataPaths }
                    Button("Caches only") { inspection.selected = ready.inventory.cachePaths }
                    Divider()
                    Button("Deselect all") { inspection.selected = [] }
                }.fixedSize().disabled(store.working)
            }
        }.padding(.horizontal, 22).frame(height: 54)
    }

    private var footer: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                Text("\(selection.count.formatted()) selected · \(DiskFormat.bytes(selectedBytes))").font(.system(size: 15, weight: .semibold)).monospacedDigit()
                Text(running ? "Quit this app before reviewing removal" : phase.ready == nil ? "Check files before reviewing removal" : selection.contains(app.path) ? "Move to Trash · you can put items back" : "App stays · selected data moves to Trash")
                    .font(.system(size: 13)).foregroundStyle(EbbTheme.muted).lineLimit(2)
            }.frame(maxWidth: .infinity, alignment: .leading)
            if running { Button("Quit app") { activity.requestQuit(path: app.path) }.disabled(store.working) }
            Button(selection.contains(app.path) || selection.isEmpty ? "Review removal…" : "Review app data…") { if let ready = phase.ready { review(ready) } }
                .buttonStyle(.borderedProminent).controlSize(.large).tint(EbbTheme.green)
                .disabled(selection.isEmpty || running || store.working || phase.ready == nil)
        }.padding(.horizontal, 20).frame(height: 88).background(EbbTheme.panel)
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
        case .ready(let ready): ready.report.complete ? "Files checked" : "Some locations need a separate review"
        case .expired: "Check again before removal"
        case .failed: "Couldn’t check this app"
        }
    }
    private var placeholderTitle: String {
        switch phase { case .checking, .refreshing: "Checking this app"; case .failed: "Check unavailable"; case .cancelling: "Stopping check"; default: "Check this app’s files" }
    }
    private var placeholderMessage: String {
        if case .failed(_, let message) = phase { return message }
        return "The app and its related files appear here. A full disk scan isn’t needed."
    }
}
