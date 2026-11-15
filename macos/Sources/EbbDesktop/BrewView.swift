import EbbRuntime
import SwiftUI

struct BrewView: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: BrewState
    @State private var showError = false
    init(store: EbbStore) { self.store = store; state = store.brewState }
    private var allowed: Bool { store.status?.sandboxed == false && !store.working }
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 20) {
                EbbPageHeading(title: "Homebrew", subtitle: "Installed tools, applications and available package updates.")
                Spacer(minLength: 0)
                Button(state.inventory == nil ? "Read inventory" : "Read again") { Task { if allowed { await state.read() } } }.disabled(!allowed)
                Button("Refresh catalog…") { Task { if allowed { await state.prepare(nil) } } }.disabled(!allowed)
            }.padding(.horizontal, 24).padding(.top, 22).padding(.bottom, 14)
            HStack(spacing: 10) {
                if state.work != nil { ProgressView().controlSize(.small).frame(width: 16) }
                Text(state.work?.title ?? (store.status?.sandboxed != false ? "Homebrew management is unavailable in Demo or before connecting." : state.notice))
                    .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).lineLimit(2)
                Spacer(minLength: 10)
                if state.isRunning { Button(state.work == .stopping ? "Stopping…" : "Stop") { state.requestStop() }.disabled(state.work == .stopping) }
                if state.error != nil { Button("Details") { showError = true }.popover(isPresented: $showError) { MaintenanceFailureDetails(message: state.error ?? "") } }
            }.padding(.horizontal, 24).frame(height: 46)
            Divider()
            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    VStack(spacing: 12) {
                        EbbSearchField(prompt: "Find a Homebrew package", text: $state.query)
                        Picker("Show Homebrew packages", selection: $state.filter) { ForEach(BrewFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.labelsHidden()
                        HStack {
                            Text("\(state.listing.count) shown · \(state.inventory?.packages.count ?? 0) installed").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                            Spacer(minLength: 0)
                        }
                    }.padding(18)
                    BrewPackageList(state: state)
                    Divider().opacity(0.5)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(state.inventory?.executable ?? "This Mac’s Homebrew installation").font(.system(size: 12)).textSelection(.enabled)
                        Text(state.inventory?.catalogRefreshedAt.map { "Catalog refreshed here " + $0.formatted(date: .abbreviated, time: .shortened) } ?? "Catalog freshness unknown · refresh to check configured sources")
                            .font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(18).frame(height: 90, alignment: .topLeading)
                }.frame(width: 345)
                Divider()
                if let package = state.selected {
                    BrewPackageInspector(package: package, enabled: allowed, reveal: store.reveal, manage: { operation in Task { if allowed { await state.prepare(operation, for: package) } } }) { Task { if allowed { await state.prepare(package) } } }
                } else {
                    EmptyState(title: emptyTitle, message: emptyMessage, symbol: "shippingbox") {
                        if state.inventory != nil && state.filter != .all { Button("Show all installed") { state.filter = .all } }
                    }
                }
            }
        }
    }
    private var emptyTitle: String { state.inventory == nil ? "Homebrew on this Mac" : state.filter == .updates && state.query.isEmpty ? "No updates reported in this catalog" : "No matching packages" }
    private var emptyMessage: String {
        if state.inventory == nil { return "Read the installed inventory first, or refresh Homebrew’s catalog to check its configured sources. Missing metadata may be fetched by Homebrew." }
        if state.filter == .updates && state.query.isEmpty { return "Homebrew reports no versioned updates in this catalog. Apps with their own updater are included when Homebrew reports an update. Sparkle and App Store updates aren’t checked here." }
        return "Try another name, version or package type."
    }
}
