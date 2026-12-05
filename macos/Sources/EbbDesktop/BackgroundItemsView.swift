import AppKit
import EbbRuntime
import ServiceManagement
import SwiftUI

struct BackgroundItemsView: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: BackgroundItemsState
    @State private var showsDetails = false
    init(store: EbbStore) { self.store = store; state = store.backgroundItemsState }
    private var demo: Bool { store.status?.sandboxed == true || ProcessInfo.processInfo.environment["EBB_SANDBOX"] == "1" }
    private var allowed: Bool { !demo && !store.working && !state.loading }
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 20) {
                EbbPageHeading(title: "Background helpers", subtitle: "See what supports your apps and choose what starts for your account.")
                Spacer(minLength: 0)
                Button("Login Items settings…", action: openLoginItems).disabled(demo)
                Button("Refresh") { state.requestRefresh() }.disabled(state.loading || state.isRunning)
            }.padding(.horizontal, 24).padding(.top, 22).padding(.bottom, 14)
            HStack(spacing: 10) {
                Text(state.work?.title ?? (state.loading ? "Reading helper configurations…" : demo ? "Helper controls are unavailable in Demo." : inventoryIncomplete && state.error == nil ? "Some configuration folders couldn’t be read · result is incomplete" : state.notice))
                    .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).lineLimit(1).truncationMode(.middle).help(state.error ?? state.notice)
                if state.loading || state.isRunning { ProgressView().controlSize(.small).frame(width: 16) }
                Spacer(minLength: 8)
                if state.error != nil || state.snapshot?.limited == true || state.snapshot?.unreadableSources.isEmpty == false {
                    Button { showsDetails = true } label: { Image(systemName: "info.circle") }.buttonStyle(.borderless).help("Show helper details").accessibilityLabel("Show helper status details")
                        .popover(isPresented: $showsDetails) { MaintenanceFailureDetails(message: details) }
                }
                if state.isRunning { Button(state.work == .stopping ? "Stopping…" : "Stop") { state.requestStop() }.disabled(state.work == .stopping) }
                else if let date = state.snapshot?.checkedAt { Text("Read " + date.formatted(date: .omitted, time: .shortened)).font(.system(size: 12)).foregroundStyle(EbbTheme.secondary) }
            }.padding(.horizontal, 24).frame(height: 44)
            Divider()
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    VStack(spacing: 12) {
                        EbbSearchField(prompt: "Find a helper", text: $state.query)
                        BackgroundFilterPicker(selection: $state.filter).frame(height: 24)
                        HStack { Text("\(state.listing.count.formatted()) shown · " + (inventoryIncomplete ? "partial result" : "\(state.snapshot?.items.count ?? 0) configured")).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary); Spacer(minLength: 0) }
                    }.padding(18)
                    BackgroundItemsList(state: state, reveal: store.reveal)
                }.frame(width: 345)
                Divider()
                if let item = state.selected {
                    let earlier = store.earlierApplication(for: item)
                    let watch = store.removedApps.session?.id
                    BackgroundHelperInspector(item: item, checked: state.checked, conflictingConfiguration: state.conflictingConfiguration,
                                              earlierAppName: earlier?.application.name,
                                              earlierAppEnabled: store.applicationObservationMayRead && !state.loading && state.error == nil,
                                              openEarlierApp: {
                                                  guard let earlier, let watch else { return }
                                                  store.showEarlierApplication(for: item, candidateID: earlier.id, sessionID: watch)
                                              },
                                              enabled: allowed, reveal: store.reveal, check: { Task { if allowed { await state.check(item) } } },
                                              prepare: { action in Task { if allowed { await state.prepare(action, for: item) } } })
                } else {
                    EmptyState(title: emptyTitle, message: emptyMessage, symbol: "app.connected.to.app.below.fill") { EmptyView() }
                }
            }
        }.background(EbbTheme.paper).foregroundStyle(EbbTheme.ink).task(id: state.revision) { await state.load() }
            .sheet(item: $state.review) { review in BackgroundControlReviewView(review: review, allowed: allowed) { Task { if allowed { await state.perform(review) } } }.buttonStyle(EbbButtonStyle()) }
    }
    private var inventoryIncomplete: Bool { state.snapshot.map { $0.limited || !$0.unreadableSources.isEmpty } ?? false }
    private var emptyMessage: String {
        if state.snapshot == nil { return "Read third-party LaunchAgents and LaunchDaemons. Other login items are available in System Settings." }
        if inventoryIncomplete && state.snapshot?.items.isEmpty == true { return "Refresh to try again, or open Login Items settings. This result doesn’t cover every configuration folder." }
        if state.snapshot?.items.isEmpty == true { return "No third-party LaunchAgents or LaunchDaemons were found in the checked folders." }
        return "Try another name or filter. Configuration presence alone doesn’t report a running process."
    }
    private var emptyTitle: String { state.loading ? "Reading helpers…" : state.error != nil && state.snapshot == nil ? "Couldn’t read helper configurations" : state.snapshot == nil ? "Background helpers" : inventoryIncomplete && state.snapshot?.items.isEmpty == true ? "Some locations couldn’t be checked" : state.listing.isEmpty && !state.query.isEmpty ? "No matching helpers" : "No configurations in this group" }
    private var details: String {
        ([state.error, state.snapshot?.limited == true ? "The inventory reached its read budget. This is a partial result." : nil,
          state.snapshot?.unreadableSources.isEmpty == false ? "Could not read: " + (state.snapshot?.unreadableSources.map(\.title).joined(separator: ", ") ?? "") : nil].compactMap { $0 }).joined(separator: "\n\n")
    }
    private func openLoginItems() {
        if #available(macOS 13.0, *) { SMAppService.openSystemSettingsLoginItems() }
        else if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.systempreferences") { NSWorkspace.shared.open(app) }
    }
}
