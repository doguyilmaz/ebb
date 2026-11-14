import AppKit
import EbbRuntime
import ServiceManagement
import SwiftUI

struct BackgroundItemsView: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: BackgroundItemsState
    init(store: EbbStore) { self.store = store; state = store.backgroundItemsState }

    var body: some View {
        let all = state.snapshot?.items ?? []
        let incomplete = state.snapshot.map { $0.limited || !$0.unreadableSources.isEmpty } ?? false
        let visible = all.filter { state.filter.includes($0) && (state.query.isEmpty || $0.title.localizedCaseInsensitiveContains(state.query) || $0.label.localizedCaseInsensitiveContains(state.query)) }
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                EbbPageHeading(title: "Background items", subtitle: "Review app helpers and where they come from.")
                Spacer(minLength: 12)
                Button("Login Items settings…", action: openLoginItems).disabled(store.status?.sandboxed == true)
                Button("Refresh") { state.requestRefresh() }.disabled(state.loading)
            }.padding(24)
            HStack(spacing: 20) {
                BackgroundFilterPicker(selection: $state.filter).frame(width: 310)
                EbbSearchField(prompt: "Find a helper", text: $state.query).frame(maxWidth: 360)
                Spacer(minLength: 0)
                if state.loading { ProgressView().controlSize(.small) }
                Text("\(visible.count.formatted()) \(visible.count == 1 ? "item" : "items")").font(.system(size: 13)).foregroundStyle(EbbTheme.muted).fixedSize()
            }.padding(.horizontal, 24).padding(.bottom, 20)
            Divider()
            if let error = state.error {
                EmptyState(title: "Could not read background items", message: error, symbol: "exclamationmark.circle") { Button("Try again") { state.requestRefresh() } }
            } else if visible.isEmpty {
                EmptyState(title: state.loading ? "Reading background items…" : all.isEmpty && incomplete ? "Some locations could not be checked" : all.isEmpty ? "No configurations found" : "No matching items", message: all.isEmpty && incomplete ? "Check access and refresh to try again. This result is incomplete." : all.isEmpty ? "This view reads third-party LaunchAgents and LaunchDaemons. Other login items are managed in System Settings." : "Try another search or item group.", symbol: "app.connected.to.app.below.fill") { EmptyView() }
            } else {
                BackgroundItemsList(items: visible, reveal: store.reveal)
            }
            Divider()
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Configured helpers · macOS manages running status and login permissions.")
                    Spacer(minLength: 10)
                    if let date = state.snapshot?.checkedAt { Text("Checked " + date.formatted(date: .omitted, time: .shortened)).fixedSize() }
                }
                if state.snapshot?.limited == true { Text("Showing a partial result. Refresh to check again or inspect the folders in Finder.").foregroundStyle(EbbTheme.orange) }
                if state.filter == .review { Text("An unavailable file may be on a disconnected disk. Review its location before changing anything.") }
                if let sources = state.snapshot?.unreadableSources, !sources.isEmpty {
                    Text("Could not read: " + sources.map(\.title).joined(separator: ", ")).foregroundStyle(EbbTheme.orange)
                }
            }.font(.system(size: 12)).foregroundStyle(EbbTheme.muted).padding(20).frame(maxWidth: .infinity, alignment: .leading).background(EbbTheme.panel)
        }.task(id: state.revision) { await state.load() }
    }

    private func openLoginItems() {
        if #available(macOS 13.0, *) { SMAppService.openSystemSettingsLoginItems() }
        else if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.systempreferences") { NSWorkspace.shared.open(app) }
    }
}
