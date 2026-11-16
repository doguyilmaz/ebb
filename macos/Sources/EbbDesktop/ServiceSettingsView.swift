import EbbCore
import EbbRuntime
import SwiftUI

struct ServiceSettingsView: View {
    @ObservedObject var store: EbbStore
    var serviceOnly = false
    @StateObject private var reviewState: ServiceReviewState
    @State private var daemon: DaemonState?
    @State private var web: WebAccess?
    @State private var ignored: [FindingView] = []
    @State private var disks: [MountedDisk] = []
    @State private var action: String?
    @State private var error: String?
    @State private var serviceError: String?
    @State private var serviceChange: ServiceChange?
    @State private var showingServiceDetails = false
    @State private var expectedReview: String?
    @State private var actionClient: EbbClient?
    @State private var webRequest: UUID?
    private let service: ServiceSettingsService
    init(store: EbbStore, serviceOnly: Bool = false, service: ServiceSettingsService = .live, initialDaemon: DaemonState? = nil, initialChange: ServiceChange? = nil) {
        self.store = store; self.serviceOnly = serviceOnly; self.service = service
        _daemon = State(initialValue: initialDaemon); _serviceChange = State(initialValue: initialChange)
        _reviewState = StateObject(wrappedValue: ServiceReviewState(inspect: service.review))
    }
    private var serviceRunning: Bool { serviceChange?.isFinished == false || (action != nil && action != "web") }
    private var sampleWorkspace: Bool { store.status?.sandboxed == true || ProcessInfo.processInfo.environment["EBB_SANDBOX"] == "1" }
    private var details: String {
        [daemon == nil ? error : nil, serviceError, serviceChange?.error, daemon?.error].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }
    private var statusDescription: String {
        guard let daemon else { return error == nil ? "Checking the background service…" : "The service status couldn’t be read." }
        guard daemon.supported else { return "Background service management is unavailable on this Mac." }
        return daemon.waiting ? "Installed. It takes over when the current connection closes." : daemon.running ? "Running since \(DiskFormat.date(daemon.started))." : daemon.installed ? "Installed, currently stopped." : "Off. ebb runs while the app is open."
    }
    private var summary: String {
        if let serviceError { return serviceError }
        if daemon == nil { return error == nil ? "Reading the current setup. No service changes are being made." : "Try again, or open Details for the full error." }
        if let serviceChange, !serviceChange.isFinished { return serviceChange.summary }
        if !(daemon?.error ?? "").isEmpty { return "A background check needs attention." }
        return serviceChange?.summary ?? "Your saved results stay available during service changes."
    }

    var body: some View {
        Group {
            if serviceOnly { serviceCard }
            else {
                HStack(alignment: .top, spacing: 18) {
                    VStack(alignment: .leading, spacing: 18) {
                        serviceCard
                        if !ignored.isEmpty {
                            EbbCard {
                                Text("Ignored findings").font(EbbTheme.strong(15))
                                WorkspaceScrollView {
                                    VStack(spacing: 12) {
                                        ForEach(ignored) { finding in
                                            HStack {
                                                Text(finding.title).lineLimit(2)
                                                Spacer()
                                                Button("Show again") { Task { await store.ignore(finding); await load() } }
                                            }
                                        }
                                    }
                                }.frame(height: min(144, CGFloat(ignored.count) * 42))
                            }
                        }
                        if daemon != nil, let error {
                            Text(error).font(.system(size: 13)).foregroundStyle(EbbTheme.orange).lineLimit(3).help(error)
                            Button("Retry") { Task { await load() } }
                        }
                    }.frame(maxWidth: .infinity, alignment: .topLeading)
                    VStack(spacing: 18) {
                        ConnectionAccessCard(access: web, connected: store.client != nil, failed: error != nil, busy: action != nil) { origin in
                            Task { await deny(origin) }
                        }
                        ConnectionDisksCard(disks: disks, loaded: web != nil, connected: store.client != nil, failed: error != nil, busy: store.working) { disk in
                            Task { await store.scan(root: disk.path) }
                        }
                    }.frame(maxWidth: .infinity, alignment: .topLeading)
                }.fixedSize(horizontal: false, vertical: true)
            }
        }.font(EbbTheme.body(14)).task(id: store.client.map(ObjectIdentifier.init)) {
            reviewState.close()
            web = nil; disks = []; ignored = []
            if action == "web" { webRequest = nil; action = nil }
            await load()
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

    private var serviceCard: some View {
        EbbCard {
            Text("Background service").font(EbbTheme.strong(15))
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
                ZStack {
                    if serviceRunning || (daemon == nil && error == nil) { ProgressView().controlSize(.small) }
                }.frame(width: 16, height: 16)
                Text(summary)
                    .font(.system(size: 13)).foregroundStyle(serviceError != nil || (daemon == nil && error != nil) || !(daemon?.error ?? "").isEmpty || ["failed", "restored"].contains(serviceChange?.phase ?? "") ? EbbTheme.orange : EbbTheme.muted)
                    .lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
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
        if action == nil, let latest = try? await service.latest() { serviceChange = latest }
        do {
            let localService = try await service.status()
            try Task.checkCancellation()
            guard store.client === client else { return }
            daemon = localService
            if action == nil, let change = localService.change { serviceChange = change }
            guard let client, !serviceOnly else { return }
            async let access: WebAccess = client.get("/web")
            async let mounted: [MountedDisk] = client.get("/volumes")
            let result = try await (access, mounted)
            try Task.checkCancellation()
            guard store.client === client else { return }
            web = result.0; disks = result.1
            if store.status?.last != nil {
                let found: FindingsResponse = try await client.get("/findings?ignored=1")
                if !Task.isCancelled, store.client === client { ignored = found.findings.filter(\.ignored) }
            }
        } catch { if !Task.isCancelled, store.client === client { self.error = error.localizedDescription } }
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
