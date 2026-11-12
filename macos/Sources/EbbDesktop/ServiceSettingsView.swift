import EbbCore
import SwiftUI

struct ServiceSettingsView: View {
    @ObservedObject var store: EbbStore
    @State private var daemon: DaemonState?
    @State private var web: WebAccess?
    @State private var ignored: [FindingView] = []
    @State private var disks: [MountedDisk] = []
    @State private var action: String?
    @State private var error: String?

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
                        if daemon.installed {
                            Button("Restart") { perform("restart") }
                            Button("Turn off") { perform("uninstall") }
                        } else { Button("Run in the background") { perform("install") } }
                        if !daemon.log.isEmpty { Button("Show log") { store.reveal(daemon.log) } }
                        if action != nil { ProgressView().controlSize(.small) }
                    }.disabled(action != nil)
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
                            Text(origin).font(EbbTheme.mono(11)).textSelection(.enabled)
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
                                Text(disk.name).font(EbbTheme.medium(12))
                                Text("\(DiskFormat.bytes(disk.free)) free · \(disk.fs)\(disk.readOnly ? " · read only" : "")").foregroundStyle(EbbTheme.muted)
                            }
                            Spacer()
                            Button("Scan") { Task { await store.scan(root: disk.path) } }.disabled(store.working)
                        }
                    }
                }
            }
            if let error { Text(error).foregroundStyle(EbbTheme.orange); Button("Retry") { Task { await load() } } }
        }.font(EbbTheme.body(12)).task { await load() }
    }

    private func load() async {
        guard let client = store.client else { return }
        error = nil
        do {
            async let service: DaemonState = client.get("/daemon")
            async let access: WebAccess = client.get("/web")
            async let mounted: [MountedDisk] = client.get("/volumes")
            let result = try await (service, access, mounted)
            try Task.checkCancellation()
            daemon = result.0; web = result.1; disks = result.2
            if store.status?.last != nil {
                let found: FindingsResponse = try await client.get("/findings?ignored=1")
                if !Task.isCancelled { ignored = found.findings.filter(\.ignored) }
            }
        } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }

    private func perform(_ name: String) {
        guard action == nil, let client = store.client else { return }
        action = name
        Task {
            defer { action = nil }
            do { daemon = try await client.post("/daemon/\(name)") }
            catch { self.error = error.localizedDescription }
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
