import EbbCore
import EbbRuntime
import SwiftUI

struct AppInstallerDiscoveryPanel: View {
    private enum Phase {
        case searching, ready(ApplicationInstallerDiscoveryResult), unavailable
    }

    private static let finder = ApplicationInstallerDiscovery()
    private let known: Set<String>
    private let close: () -> Void
    private let open: (ApplicationMetadata) -> Void
    private let search: @Sendable (@escaping @Sendable (Int, Int) async -> Void) async throws -> ApplicationInstallerDiscoveryResult
    @State private var phase = Phase.searching
    @State private var attempt = 0
    @State private var progress = 0
    @State private var total = 0

    init(known: Set<String>, close: @escaping () -> Void, open: @escaping (ApplicationMetadata) -> Void,
         search: (@Sendable (@escaping @Sendable (Int, Int) async -> Void) async throws -> ApplicationInstallerDiscoveryResult)? = nil) {
        self.known = known
        self.close = close
        self.open = open
        self.search = search ?? { update in try await Self.finder.find(progress: update) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Apps outside Applications").font(EbbTheme.title).accessibilityAddTraits(.isHeader)
                    Text("Check third-party installer records for apps in /opt and /usr/local.")
                        .font(EbbTheme.body).foregroundStyle(EbbTheme.muted).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button(isSearching ? "Cancel" : "Done", action: close)
                    .buttonStyle(.bordered).keyboardShortcut(.cancelAction)
            }.padding(22)
            WorkspaceDivider()
            content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            WorkspaceDivider()
            HStack {
                Text(footer).font(EbbTheme.caption).foregroundStyle(EbbTheme.muted).lineLimit(1)
                Spacer(minLength: 12)
                if !isSearching {
                    Button("Check again") { attempt += 1 }.buttonStyle(.bordered)
                }
            }.padding(.horizontal, 22).frame(height: AppWorkspaceMetrics.footerHeight).background(EbbTheme.panel)
        }.background(EbbTheme.paper).foregroundStyle(EbbTheme.ink)
            .task(id: attempt) { await load(attempt) }
    }

    private var isSearching: Bool {
        if case .searching = phase { return true }
        return false
    }

    @ViewBuilder private var content: some View {
        switch phase {
        case .searching:
            VStack(alignment: .leading, spacing: 10) {
                if total > 0 {
                    ProgressView(value: Double(progress), total: Double(total)) { Text("Checking installer records") }
                    Text("\(progress) of \(total) records processed").font(EbbTheme.caption).foregroundStyle(EbbTheme.muted)
                } else {
                    ProgressView("Reading the installer record list").controlSize(.small)
                }
            }.frame(maxWidth: 360, alignment: .leading).padding(22)
        case .unavailable:
            Text("Installer records couldn’t be read. You can still choose an app from the library.")
                .font(EbbTheme.body).foregroundStyle(EbbTheme.muted).padding(22)
        case .ready(let result):
            let matches = result.apps.filter { !known.contains($0.path) }
            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if !result.isComplete {
                        Label("Partial check · Some installer records couldn’t be read", systemImage: "exclamationmark.circle")
                            .font(EbbTheme.caption).foregroundStyle(EbbTheme.warning).padding(.bottom, 14)
                    }
                    if matches.isEmpty {
                        Text(result.isComplete ? "No additional apps found in these folders." : "No additional apps found in the records checked.")
                            .font(EbbTheme.body).foregroundStyle(EbbTheme.muted)
                    }
                    ForEach(matches) { app in
                        HStack(alignment: .center, spacing: 16) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(app.name).font(EbbTheme.body.weight(.semibold)).lineLimit(2)
                                Text(app.path).font(EbbTheme.caption).foregroundStyle(EbbTheme.muted)
                                    .lineLimit(1).truncationMode(.middle).help(app.path).textSelection(.enabled)
                            }.frame(maxWidth: .infinity, alignment: .leading)
                            Button("Open details") { open(app) }.buttonStyle(.bordered)
                                .accessibilityLabel("Open details for " + app.name)
                        }.padding(.vertical, 10)
                        WorkspaceDivider()
                    }
                    if result.uncheckedPaths > 0 {
                        Text("\(result.uncheckedPaths) recorded app \(result.uncheckedPaths == 1 ? "path is" : "paths are") missing or unreadable.")
                            .font(EbbTheme.caption).foregroundStyle(EbbTheme.muted).padding(.top, 14)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(22)
            }
        }
    }

    private var footer: String {
        if case .ready(let result) = phase {
            return "\(result.checkedReceipts) of \(result.totalReceipts) records read · "
                + result.checkedAt.formatted(date: .omitted, time: .shortened)
        }
        return ""
    }

    private func load(_ id: Int) async {
        phase = .searching
        progress = 0; total = 0
        do {
            let result = try await search { current, count in
                await MainActor.run {
                    if attempt == id && !Task.isCancelled { progress = current; total = count }
                }
            }
            try Task.checkCancellation()
            if attempt == id { phase = .ready(result) }
        } catch {
            if attempt == id && !Task.isCancelled { phase = .unavailable }
        }
    }
}
