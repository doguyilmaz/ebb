import EbbCore
import EbbRuntime
import SwiftUI

struct AppInstallerDiscoveryPanel: View {
    private static let finder = ApplicationInstallerDiscovery()
    @ObservedObject var session: AppInstallerDiscoverySession
    private let known: Set<String>
    private let close: () -> Void
    private let open: (ApplicationMetadata) -> Void
    private let search: AppInstallerDiscoverySession.Search
    @State private var attempt = 0

    init(session: AppInstallerDiscoverySession, known: Set<String>, close: @escaping () -> Void,
         open: @escaping (ApplicationMetadata) -> Void, search: AppInstallerDiscoverySession.Search? = nil) {
        self.session = session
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
                Button(session.report == nil && session.activity != .failed ? "Cancel" : "Done", action: close)
                    .buttonStyle(.bordered).keyboardShortcut(.cancelAction)
            }.padding(22)
            WorkspaceDivider()
            content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            WorkspaceDivider()
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    if let footer { Text(footer).foregroundStyle(EbbTheme.muted) }
                    if let message = refreshMessage { Text(message).foregroundStyle(session.activity == .failed ? EbbTheme.warning : EbbTheme.muted) }
                }.font(EbbTheme.caption).lineLimit(2)
                Spacer(minLength: 12)
                if session.report != nil || session.activity == .failed {
                    Button("Check again") { attempt += 1 }.buttonStyle(.bordered)
                        .disabled(session.activity.isChecking)
                }
            }.padding(.horizontal, 22).frame(height: AppWorkspaceMetrics.footerHeight).background(EbbTheme.panel)
        }.background(EbbTheme.paper).foregroundStyle(EbbTheme.ink)
            .task(id: attempt) { await session.read(force: attempt != 0, search: search) }
    }

    @ViewBuilder private var content: some View {
        if let report = session.report {
            results(report)
        } else if session.activity == .failed {
            Text("Installer records couldn’t be read. You can still choose an app from the library.")
                .font(EbbTheme.body).foregroundStyle(EbbTheme.muted).padding(22)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                if case .checking(let progress, let total) = session.activity, total > 0 {
                    ProgressView(value: Double(progress), total: Double(total)) { Text("Checking installer records") }
                    Text("\(progress) of \(total) records processed").font(EbbTheme.caption).foregroundStyle(EbbTheme.muted)
                } else {
                    ProgressView("Reading the installer record list").controlSize(.small)
                }
            }.frame(maxWidth: 360, alignment: .leading).padding(22)
        }
    }

    private func results(_ result: ApplicationInstallerDiscoveryResult) -> some View {
        let matches = result.apps.filter { !known.contains($0.path) }
        let copyCounts = result.apps.reduce(into: [String: Int]()) { counts, app in
            counts[app.bundleId.lowercased(), default: 0] += 1
        }
        return WorkspaceScrollView {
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
                    let count = copyCounts[app.bundleId.lowercased(), default: 0]
                    HStack(alignment: .center, spacing: 16) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(app.name).font(EbbTheme.body.weight(.semibold)).lineLimit(2)
                            Text(app.path).font(EbbTheme.caption).foregroundStyle(EbbTheme.muted)
                                .lineLimit(1).truncationMode(.middle).help(app.path).textSelection(.enabled)
                            if count > 1 {
                                Text("\(count) copies · Checks for shared files").font(EbbTheme.caption).foregroundStyle(EbbTheme.muted)
                            }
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

    private var footer: String? {
        guard let report = session.report else { return nil }
        return "\(report.checkedReceipts) of \(report.totalReceipts) records read · "
            + report.checkedAt.formatted(date: .abbreviated, time: .shortened)
    }

    private var refreshMessage: String? {
        guard session.report != nil else { return nil }
        switch session.activity {
        case .idle: return nil
        case .checking(let progress, let total):
            return total > 0 ? "Checking again · \(progress) of \(total)" : "Reading the installer record list"
        case .failed: return "Refresh failed. Showing the previous check."
        }
    }
}
