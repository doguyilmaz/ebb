import AppKit
import EbbCore
import EbbRuntime
import SwiftUI

struct ServiceSettingsView: View {
    @ObservedObject var store: EbbStore
    var serviceOnly = false
    private let showsDiskInventory: Bool
    @StateObject private var reviewState: ServiceReviewState
    @State private var daemon: DaemonState?
    @State private var web: WebAccess?
    @State private var ignored: [FindingView] = []
    @State private var ignoredLoaded = false
    @StateObject private var diskList = ConnectionDisksState()
    @State private var diskRefresh = UUID()
    @State private var action: String?
    @State private var error: String?
    @State private var serviceError: String?
    @State private var serviceChange: ServiceChange?
    @State private var showingServiceDetails = false
    @State private var expectedReview: String?
    @State private var actionClient: EbbClient?
    @State private var webRequest: UUID?
    private let service: ServiceSettingsService
    init(store: EbbStore, serviceOnly: Bool = false, showsDiskInventory: Bool = true, service: ServiceSettingsService? = nil,
         initialDaemon: DaemonState? = nil, initialChange: ServiceChange? = nil) {
        let service = service ?? store.serviceSettings
        self.store = store; self.serviceOnly = serviceOnly; self.service = service
        self.showsDiskInventory = showsDiskInventory
        _daemon = State(initialValue: initialDaemon); _serviceChange = State(initialValue: initialChange)
        _reviewState = StateObject(wrappedValue: ServiceReviewState(inspect: service.review))
    }
    private var serviceRunning: Bool { serviceChange?.isFinished == false || (action != nil && action != "web") }
    private var sampleWorkspace: Bool { store.status?.sandboxed == true || ProcessInfo.processInfo.environment["EBB_SANDBOX"] == "1" }
    private var details: String {
        [error, serviceError, serviceChange?.error, daemon?.error].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }
    private var statusDescription: String {
        guard let daemon else { return error == nil ? "Checking the background service…" : "The service status couldn’t be read." }
        guard daemon.supported else { return "Background service management is unavailable on this Mac." }
        if daemon.paused == true { return "Paused until your next login." }
        return daemon.waiting ? "Installed. It takes over when the current connection closes." : daemon.running ? "Running since \(DiskFormat.date(daemon.started))." : daemon.installed ? "Installed, currently stopped." : "Off. ebb runs while the app is open."
    }
    private var summary: String {
        if let serviceError { return serviceError }
        if daemon == nil { return error == nil ? "Reading the current setup. No service changes are being made." : "Try again, or open Details for the full error." }
        if let serviceChange, !serviceChange.isFinished { return serviceChange.summary }
        if error != nil { return "Some connection details couldn’t be read. Retry or open Details." }
        if !(daemon?.error ?? "").isEmpty { return "A background check needs attention." }
        if serviceChange?.phase == "complete", serviceChange?.action == "stop" {
            return daemon?.paused == true ? "Run ebb daemon start in Terminal to resume earlier." : "Your saved results stay available."
        }
        return serviceChange?.summary ?? "Your saved results stay available during service changes."
    }

    var body: some View {
        let displayedDisks = diskList.phase.displayed
        let diskShortcuts = displayedDisks?.owner === store.client ? displayedDisks : nil
        let diskReading = diskList.ready(for: store.client)
        let clientID = store.client.map(ObjectIdentifier.init)
        Group {
            if serviceOnly { serviceCard }
            else {
                HStack(alignment: .top, spacing: 18) {
                    VStack(alignment: .leading, spacing: 16) {
                        serviceCard
                        ConnectionFindingsCard(findings: ignored, loaded: ignoredLoaded,
                            connected: store.client != nil, failed: error != nil, busy: store.working) { finding in
                                Task { await store.ignore(finding); await load() }
                            }
                    }.frame(maxWidth: .infinity, alignment: .topLeading)
                    VStack(spacing: 16) {
                        ConnectionAccessCard(access: web, connected: store.client != nil, failed: error != nil, busy: action != nil) { origin in
                            Task { await deny(origin) }
                        }
                        ConnectionDisksCard(disks: diskShortcuts?.rows ?? [], loaded: diskShortcuts != nil,
                            connected: store.client != nil, failed: diskList.phase.didFail, busy: store.working,
                            refreshing: diskList.phase.isReading,
                            canScan: { diskShortcuts?.identity(for: $0) != nil },
                            refresh: refreshDisks,
                            scan: { disk in
                                guard let diskReading else { return }
                                Task { await diskList.activate(disk, readingID: diskReading.id, in: store) }
                            })
                    }.frame(maxWidth: .infinity, alignment: .topLeading)
                }.fixedSize(horizontal: false, vertical: true)
                    .onReceive(StorageVolumeEvent.publisher(in: NSWorkspace.shared.notificationCenter)) { _ in refreshDisks() }
            }
        }.font(EbbTheme.body).task(id: clientID) {
            reviewState.close()
            web = nil; ignored = []; ignoredLoaded = false
            if action == "web" { webRequest = nil; action = nil }
            await load()
            if serviceOnly, store.serviceUpdateRequested {
                store.serviceUpdateRequested = false
                if !Task.isCancelled, daemon?.installed == true { perform("restart") }
            }
        }
            .task(id: DiskReadKey(client: clientID, refresh: diskRefresh, visible: showsDiskInventory)) {
                if !serviceOnly { await diskList.load(from: store.client, visible: showsDiskInventory) }
            }
            .onDisappear { reviewState.close() }
            .sheet(item: Binding(get: { reviewState.request }, set: { if $0 == nil { reviewState.close() } })) { request in
                ServiceReviewView(store: store, state: reviewState, request: request) { review in
                    guard review.available, !store.working, !sampleWorkspace else { return }
                    expectedReview = review.token; actionClient = store.client; serviceError = nil; action = review.action
                }
            }
            .task(id: action ?? serviceChange?.id) {
                if let action, action != "web" { await runAction(action) }
                else if let change = serviceChange, !change.isFinished { await trackChange(change, previousPID: try? await service.pid(), client: store.client) }
            }
    }

    @ViewBuilder private var serviceCard: some View {
        if EngineLauncher.usesDesktopHelper {
            EbbCard {
                Text("Optional tools").font(EbbTheme.heading)
                Text("Scan, review and restore files in this app. No background service is required.")
                    .foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
                Divider()
                Label("Terminal, MCP and web access", systemImage: "terminal")
                Label("Scheduled background scans", systemImage: "clock")
                Text("For these tools, download the universal archive. Quit ebb and replace the app to enable service controls.")
                    .foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
                if let target = Bundle.main.object(forInfoDictionaryKey: "EbbToolsURL") as? String,
                   let url = URL(string: target), url.scheme == "https", url.host == "github.com" {
                    Link(destination: url) { Label("View downloads", systemImage: "arrow.up.right.square") }
                }
            }
        } else {
            backgroundServiceCard
        }
    }

    private var backgroundServiceCard: some View {
        EbbCard {
            Text("Background service").font(EbbTheme.heading)
            Text(statusDescription)
                .foregroundStyle(EbbTheme.secondary).lineLimit(2).frame(minHeight: 36, alignment: .topLeading)
            Text("Keeps your scan fresh while the Mac is idle and on power. It never cleans by itself.")
                .foregroundStyle(EbbTheme.muted)
            HStack {
              if let daemon, daemon.supported {
                Group {
                    if daemon.installed {
                        Button("Update or restart…") { perform("restart") }
                        Button("Turn off…") { perform("uninstall") }
                    } else { Button("Run in the background…") { perform("install") } }
                }.disabled(action != nil || serviceRunning || serviceChange?.recovery == true || store.working || sampleWorkspace)
                    .help(sampleWorkspace ? "Service changes are unavailable in the sample workspace." : "Review the service setup before confirming a change")
              } else if daemon == nil, error != nil {
                Button("Try again") { Task { await load() } }
              }
            }.frame(height: 28, alignment: .leading)
            HStack(alignment: .top, spacing: 8) {
                Text(summary)
                    .font(.system(size: 13)).foregroundStyle(serviceError != nil || error != nil || !(daemon?.error ?? "").isEmpty || ["failed", "restored"].contains(serviceChange?.phase ?? "") ? EbbTheme.orange : EbbTheme.muted)
                    .lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                if serviceRunning || (daemon == nil && error == nil) {
                    ProgressView().controlSize(.small).frame(width: 16, height: 16)
                }
            }.frame(height: 38, alignment: .top)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    if let daemon, !daemon.log.isEmpty { Button("Service log") { store.reveal(daemon.log) } }
                    let hasDetails = !details.isEmpty
                    Button("Details") { showingServiceDetails = true }
                        .opacity(hasDetails ? 1 : 0).disabled(!hasDetails).accessibilityHidden(!hasDetails)
                        .popover(isPresented: $showingServiceDetails) {
                            WorkspaceScrollView { Text(details).font(.system(size: 14)).textSelection(.enabled).padding(18) }.frame(width: 390, height: 240)
                        }
                    let hasLog = !(serviceChange?.log ?? "").isEmpty
                    Button("Change log") { if let log = serviceChange?.log { store.reveal(log) } }
                        .opacity(hasLog ? 1 : 0).disabled(!hasLog).accessibilityHidden(!hasLog)
                    let canRetry = daemon != nil && error != nil
                    Button("Retry") { Task { await load() } }
                        .opacity(canRetry ? 1 : 0).disabled(!canRetry).accessibilityHidden(!canRetry)
                }.frame(height: 24)
                let needsRecovery = serviceChange?.recovery == true
                Button("Restore previous setup…") { perform("recover") }
                    .opacity(needsRecovery ? 1 : 0).accessibilityHidden(!needsRecovery)
                    .disabled(!needsRecovery || serviceRunning || store.working || sampleWorkspace)
                    .frame(height: 24)
            }.font(.system(size: 13)).buttonStyle(.borderless).frame(height: 56, alignment: .topLeading)
        }
    }

    private func load() async {
        let client = store.client
        error = nil
        if !EngineLauncher.usesDesktopHelper, action == nil, let latest = try? await service.latest() { serviceChange = latest }
        do {
            let localService = try await service.status()
            try Task.checkCancellation()
            guard store.client === client else { return }
            daemon = localService
            if action == nil, let change = localService.change { serviceChange = change }
            guard let client, !serviceOnly else { return }
            let access: WebAccess = try await client.get("/web")
            try Task.checkCancellation()
            guard store.client === client else { return }
            web = access
            if store.status?.last != nil {
                let found: FindingsResponse = try await client.get("/findings?ignored=1")
                if !Task.isCancelled, store.client === client { ignored = found.findings.filter(\.ignored); ignoredLoaded = true }
            } else { ignored = []; ignoredLoaded = true }
        } catch { if !Task.isCancelled, store.client === client { self.error = error.localizedDescription } }
    }

    private func refreshDisks() {
        diskList.invalidate()
        diskRefresh = UUID()
    }

    private struct DiskReadKey: Equatable {
        let client: ObjectIdentifier?
        let refresh: UUID
        let visible: Bool
    }

    private func perform(_ name: String) {
        guard action == nil, !serviceRunning, !store.working, !sampleWorkspace, let action = ServiceAction(rawValue: name) else { return }
        reviewState.open(action, client: store.client)
    }

    private func runAction(_ name: String) async {
        let client = actionClient
        defer { action = nil; expectedReview = nil; actionClient = nil }
        do {
            guard let serviceAction = ServiceAction(rawValue: name) else { return }
            guard store.client === client, let expectedReview else { serviceError = "The connection changed. Review the service again."; return }
            let previousPID = try? await service.pid()
            let queued = try await service.start(serviceAction, expectedReview)
            serviceChange = queued
            await trackChange(queued, previousPID: previousPID, client: client)
        } catch {
            if !Task.isCancelled, store.client === client { serviceError = error.localizedDescription }
        }
    }

    private func trackChange(_ queued: ServiceChange, previousPID: Int?, client: EbbClient?) async {
        do {
            let observation = try await ServiceChangeMonitor(service: service).follow(queued) { serviceChange = $0 }
            switch observation {
            case .finished(let change), .superseded(let change):
                        if store.client === client, change.phase == "complete" || change.phase == "restored" {
                            let currentPID = try? await service.pid()
                            if currentPID != previousPID || client == nil { await store.reconnect() }
                            else { await store.refresh() }
                            await load()
                        }
            case .timedOut:
                if store.client === client { serviceError = "The change has not finished. Check its log before trying again." }
            }
        } catch {
            if !Task.isCancelled, store.client === client { serviceError = error.localizedDescription }
        }
    }

    private func deny(_ origin: String) async {
        guard action == nil, let client = store.client else { return }
        let request = UUID(); webRequest = request
        action = "web"
        defer { if webRequest == request { webRequest = nil; if action == "web" { action = nil } } }
        do {
            let _: EmptyResponse = try await client.post("/web/deny", body: ["origin": origin])
            let current: WebAccess = try await client.get("/web")
            guard store.client === client, !Task.isCancelled else { return }; web = current
        } catch { if store.client === client, !Task.isCancelled { self.error = error.localizedDescription } }
    }
}
