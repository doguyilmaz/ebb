import EbbCore
import EbbRuntime
import SwiftUI

struct ServiceSettingsView: View {
    @ObservedObject var store: EbbStore
    @State private var daemon: DaemonState?
    @State private var web: WebAccess?
    @State private var ignored: [FindingView] = []
    @State private var disks: [MountedDisk] = []
    @State private var action: String?
    @State private var error: String?
    @State private var serviceError: String?
    @State private var serviceChange: ServiceChange?
    @State private var showingServiceDetails = false
    private let changeReader = ServiceChangeReader()
    private let serviceController = ServiceChangeController()
    private var serviceRunning: Bool { serviceChange?.isFinished == false || (action != nil && action != "web") }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let daemon, daemon.supported {
                EbbCard {
                    Text("Background service").font(EbbTheme.strong(15))
                    Text(daemon.waiting ? "Installed. It takes over when the current engine stops." : daemon.running ? "Running since \(DiskFormat.date(daemon.started))." : daemon.installed ? "Installed, currently stopped." : "Off. The engine runs while you use ebb.")
                        .foregroundStyle(EbbTheme.secondary)
                    Text("Keeps your scan fresh while the Mac is idle and on power. It never cleans by itself.")
                        .foregroundStyle(EbbTheme.muted)
                    if !daemon.error.isEmpty { Text(daemon.error).foregroundStyle(EbbTheme.orange) }
                    HStack {
                        Group {
                            if daemon.installed {
                                Button("Restart") { perform("restart") }
                                Button("Turn off") { perform("uninstall") }
                            } else { Button("Run in the background") { perform("install") } }
                        }.disabled(action != nil || serviceRunning || serviceChange?.recovery == true || store.working || store.status?.sandboxed == true)
                            .help(store.status?.sandboxed == true ? "Service changes are unavailable in the sample workspace." : "Background service controls")
                        if !daemon.log.isEmpty { Button("Show log") { store.reveal(daemon.log) } }
                    }
                    HStack(alignment: .top, spacing: 8) {
                        ProgressView().controlSize(.small).opacity(serviceRunning ? 1 : 0).frame(width: 16, height: 16)
                        Text(serviceError ?? serviceChange?.summary ?? "Your saved results stay available during service changes.")
                            .font(.system(size: 13)).foregroundStyle(serviceError != nil || ["failed", "restored"].contains(serviceChange?.phase ?? "") ? EbbTheme.orange : EbbTheme.muted)
                            .lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                    }.frame(height: 38, alignment: .top)
                    HStack(spacing: 14) {
                        let hasDetails = !(serviceChange?.error ?? "").isEmpty
                        Button("Details") { showingServiceDetails = true }
                            .opacity(hasDetails ? 1 : 0).disabled(!hasDetails).accessibilityHidden(!hasDetails)
                            .popover(isPresented: $showingServiceDetails) {
                                Text(serviceChange?.error ?? "").font(.system(size: 14)).textSelection(.enabled).padding(18).frame(width: 360)
                            }
                        let hasLog = !(serviceChange?.log ?? "").isEmpty
                        Button("Show change log") { if let log = serviceChange?.log { store.reveal(log) } }
                            .opacity(hasLog ? 1 : 0).disabled(!hasLog).accessibilityHidden(!hasLog)
                        let needsRecovery = serviceChange?.recovery == true
                        Button("Restore previous setup") { perform("recover") }
                            .opacity(needsRecovery ? 1 : 0).accessibilityHidden(!needsRecovery)
                            .disabled(!needsRecovery || serviceRunning || store.working || store.status?.sandboxed == true)
                        Spacer(minLength: 0)
                    }.font(.system(size: 13)).frame(height: 24)
                }
            }
            if !ignored.isEmpty {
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
            if let web {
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
            if !disks.isEmpty {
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
        }.font(EbbTheme.body(14)).task { await load() }
            .task(id: action ?? serviceChange?.id) {
                if let action, action != "web" { await runAction(action) }
                else if let change = serviceChange, !change.isFinished { await trackChange(change, previousPID: try? await changeReader.enginePID()) }
            }
    }

    private func load() async {
        guard let client = store.client else { return }
        error = nil
        if action == nil, let latest = try? await changeReader.latest() { serviceChange = latest }
        do {
            async let service: DaemonState = client.get("/daemon")
            async let access: WebAccess = client.get("/web")
            async let mounted: [MountedDisk] = client.get("/volumes")
            let result = try await (service, access, mounted)
            try Task.checkCancellation()
            daemon = result.0; web = result.1; disks = result.2
            if action == nil, let change = result.0.change { serviceChange = change }
            if store.status?.last != nil {
                let found: FindingsResponse = try await client.get("/findings?ignored=1")
                if !Task.isCancelled { ignored = found.findings.filter(\.ignored) }
            }
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }

    private func perform(_ name: String) {
        guard action == nil, !serviceRunning, !store.working, store.status?.sandboxed != true else { return }
        serviceError = nil
        action = name
    }

    private func runAction(_ name: String) async {
        defer { action = nil }
        do {
            guard let serviceAction = ServiceAction(rawValue: name) else { return }
            let previousPID = try? await changeReader.enginePID()
            let queued = try await serviceController.start(serviceAction)
            serviceChange = queued
            await trackChange(queued, previousPID: previousPID)
        } catch {
            if !Task.isCancelled { serviceError = error.localizedDescription }
        }
    }

    private func trackChange(_ queued: ServiceChange, previousPID: Int?) async {
        do {
            let deadline = Date().addingTimeInterval(70)
            while Date() < deadline {
                try Task.checkCancellation()
                if let change = try await changeReader.read(id: queued.id) {
                    serviceChange = change
                    if change.isFinished {
                        if change.phase == "complete" || change.phase == "restored" {
                            let currentPID = try? await changeReader.enginePID()
                            if currentPID != previousPID { await store.reconnect() }
                            else { await store.refresh() }
                            await load()
                        }
                        return
                    }
                }
                try await Task.sleep(nanoseconds: 300_000_000)
            }
            serviceError = "The change has not finished. Check its log before trying again."
        } catch {
            if !Task.isCancelled { serviceError = error.localizedDescription }
        }
    }

    private func deny(_ origin: String) async {
        guard action == nil, let client = store.client else { return }
        action = "web"
        defer { action = nil }
        do {
            let _: EmptyResponse = try await client.post("/web/deny", body: ["origin": origin])
            web = try await client.get("/web")
        } catch { self.error = error.localizedDescription }
    }
}
