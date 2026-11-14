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
        [serviceError, serviceChange?.error, daemon?.error].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }
    private var summary: String {
        if let serviceError { return serviceError }
        if let serviceChange, !serviceChange.isFinished { return serviceChange.summary }
        if !(daemon?.error ?? "").isEmpty { return "A background check needs attention." }
        return serviceChange?.summary ?? "Your saved results stay available during service changes."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let daemon, daemon.supported {
                EbbCard {
                    Text("Background service").font(EbbTheme.strong(15))
                    Text(daemon.waiting ? "Installed. It takes over when the current connection closes." : daemon.running ? "Running since \(DiskFormat.date(daemon.started))." : daemon.installed ? "Installed, currently stopped." : "Off. ebb runs while the app is open.")
                        .foregroundStyle(EbbTheme.secondary).lineLimit(2).frame(minHeight: 36, alignment: .topLeading)
                    Text("Keeps your scan fresh while the Mac is idle and on power. It never cleans by itself.")
                        .foregroundStyle(EbbTheme.muted)
                    HStack {
                        Group {
                            if daemon.installed {
                                Button("Review update or restart…") { perform("restart") }
                                Button("Turn off…") { perform("uninstall") }
                            } else { Button("Run in the background…") { perform("install") } }
                        }.disabled(action != nil || serviceRunning || serviceChange?.recovery == true || store.working || sampleWorkspace)
                            .help(sampleWorkspace ? "Service changes are unavailable in the sample workspace." : "Review the service setup before confirming a change")
                        if !daemon.log.isEmpty { Button("Show log") { store.reveal(daemon.log) } }
                    }
                    HStack(alignment: .top, spacing: 8) {
                        ProgressView().controlSize(.small).opacity(serviceRunning ? 1 : 0).frame(width: 16, height: 16)
                        Text(summary)
                            .font(.system(size: 13)).foregroundStyle(serviceError != nil || !daemon.error.isEmpty || ["failed", "restored"].contains(serviceChange?.phase ?? "") ? EbbTheme.orange : EbbTheme.muted)
                            .lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                    }.frame(height: 38, alignment: .top)
                    HStack(spacing: 14) {
                        let hasDetails = !details.isEmpty
                        Button("Details") { showingServiceDetails = true }
                            .opacity(hasDetails ? 1 : 0).disabled(!hasDetails).accessibilityHidden(!hasDetails)
                            .popover(isPresented: $showingServiceDetails) {
                                WorkspaceScrollView { Text(details).font(.system(size: 14)).textSelection(.enabled).padding(18) }.frame(width: 390, height: 240)
                            }
                        let hasLog = !(serviceChange?.log ?? "").isEmpty
                        Button("Show change log") { if let log = serviceChange?.log { store.reveal(log) } }
                            .opacity(hasLog ? 1 : 0).disabled(!hasLog).accessibilityHidden(!hasLog)
                        let needsRecovery = serviceChange?.recovery == true
                        Button("Restore previous setup…") { perform("recover") }
                            .opacity(needsRecovery ? 1 : 0).accessibilityHidden(!needsRecovery)
                            .disabled(!needsRecovery || serviceRunning || store.working || sampleWorkspace)
                        Spacer(minLength: 0)
                    }.font(.system(size: 13)).frame(height: 24)
                }
            }
            if !serviceOnly, !ignored.isEmpty {
                EbbCard {
                    Text("Ignored findings").font(EbbTheme.strong(15))
                    ForEach(ignored) { finding in
                        HStack {
                            Text(finding.title)
                            Spacer()
                            Button("Show again") {
                                Task { await store.ignore(finding); await load() }
                            }
                        }
                    }
                }
            }
            if !serviceOnly, let web {
                EbbCard {
                    Text("Web access").font(EbbTheme.strong(15))
                    Text("Pages allowed to connect to the engine on this Mac.").foregroundStyle(EbbTheme.muted)
                    ForEach(web.allowed, id: \.self) { origin in
                        HStack {
                            Text(origin).font(EbbTheme.mono(13)).textSelection(.enabled)
                            if web.paired.contains(origin) { EbbBadge(text: "Paired") }
                            Spacer()
                            Button("Remove") { Task { await deny(origin) } }.disabled(action != nil)
                        }
                    }
                    if web.allowed.isEmpty { Text("No pages are allowed.").foregroundStyle(EbbTheme.muted) }
                }
            }
            if !serviceOnly, !disks.isEmpty {
                EbbCard {
                    Text("Available disks").font(EbbTheme.strong(15))
                    ForEach(disks) { disk in
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(disk.name).font(EbbTheme.medium(14))
                                Text("\(DiskFormat.bytes(disk.free)) free · \(disk.fs)\(disk.readOnly ? " · read only" : "")").foregroundStyle(EbbTheme.muted)
                            }
                            Spacer()
                            Button("Scan") { Task { await store.scan(root: disk.path) } }.disabled(store.working)
                        }
                    }
                }
            }
            if let error { Text(error).foregroundStyle(EbbTheme.orange); Button("Retry") { Task { await load() } } }
        }.font(EbbTheme.body(14)).task(id: store.client.map(ObjectIdentifier.init)) {
            reviewState.close()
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
