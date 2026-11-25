import EbbRuntime
import SwiftUI

struct BrewView: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: BrewState
    @State private var showingInstallation = false
    @State private var listRevealRequest: UUID?
    init(store: EbbStore) { self.store = store; state = store.brewState }
    private var allowed: Bool { store.status?.sandboxed == false && !store.working }
    private var unavailable: String? {
        if store.status?.sandboxed == true { return "Homebrew actions are paused in Demo" }
        return store.status == nil ? "Connect to manage Homebrew on this Mac" : nil
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                EbbPageHeading(title: "Homebrew", subtitle: "Review updates and manage what Homebrew installed.")
                Button(state.inventory == nil ? "Read inventory" : "Read again") { Task { if allowed { await state.read() } } }.disabled(!allowed)
                    .buttonStyle(EbbButtonStyle(tone: state.inventoryNeedsRefresh ? .primary : .secondary))
                let installation = state.selectedInstallation
                Button("Refresh catalog…") { Task { if allowed, state.selectedInstallation == installation { await state.prepare(nil) } } }
                    .disabled(!allowed || state.inventoryNeedsRefresh)
            }.padding(.horizontal, 24).frame(height: 78)
            VStack(spacing: 0) {
                BrewOperationStatus(state: state, unavailable: unavailable, showPackage: {
                    if let package = state.operationPackage { state.selectedID = package.id }
                })
                WorkspaceDivider()
                HStack(spacing: 0) {
                    packageList.frame(width: 345)
                    WorkspaceDivider(axis: .vertical)
                    inspector
                }
                WorkspaceDivider()
                inventoryFooter
            }.modifier(StorageWorkspacePanel())
                .padding(.horizontal, StorageWorkspaceLayout.inset)
                .padding(.bottom, StorageWorkspaceLayout.bottomInset)
        }.onAppear { state.acknowledgeResult() }
            .task(id: store.status?.sandboxed) {
                guard store.status?.sandboxed == false else { return }
                await state.loadInstallations()
            }
            .onChange(of: state.hasUnreadResult) { if $0 { state.acknowledgeResult() } }
    }

    private var packageList: some View {
        VStack(spacing: 0) {
            VStack(spacing: 12) {
                EbbSearchField(prompt: "Find a Homebrew package", text: $state.query)
                HStack {
                    Text("\(state.listing.count.formatted()) shown").font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    Spacer(minLength: 8)
                    Picker("Show Homebrew packages", selection: $state.filter) {
                        ForEach(BrewFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }.labelsHidden().frame(width: 186)
                }
            }.padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 12)
            WorkspaceDivider()
            BrewPackageList(state: state, insetWorkspace: true, revealRequest: listRevealRequest)
                .overlay {
                    if state.listing.isEmpty, state.inventory != nil {
                        EmptyState(title: state.filter == .updates && state.query.isEmpty ? "No updates in this list" : "No matching packages",
                                   message: state.query.isEmpty ? "Choose All installed to see the rest of the inventory." : "Try another name, version or package type.",
                                   symbol: "shippingbox", background: .clear) {
                            if !state.selectedOutsideResults && (state.filter != .all || !state.query.isEmpty) {
                                Button("Show all installed") { state.revealSelection() }
                            }
                        }
                    }
                }
            WorkspaceDivider()
            HStack(spacing: 10) {
                if state.selectedOutsideResults {
                    Text("Open package is outside this list").lineLimit(1)
                    Spacer(minLength: 0)
                    Button("Show in list") {
                        state.revealSelection()
                        listRevealRequest = UUID()
                    }.buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
                } else {
                    Text("\((state.inventory?.packages.count ?? 0).formatted()) installed")
                    Spacer(minLength: 0)
                }
            }.font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).padding(.horizontal, 18).frame(height: 42)
        }
    }

    @ViewBuilder private var inspector: some View {
        if let package = state.selected {
            let installed = state.installedPackage(package.id) != nil
            let executable = state.inventory?.executable
            BrewPackageInspector(package: package, enabled: allowed, installed: installed, needsRead: state.inventoryNeedsRefresh,
                                 reveal: store.reveal, manage: { operation in
                Task { if canChange(package, from: executable) { await state.prepare(operation, for: package) } }
            }) {
                Task { if canChange(package, from: executable) { await state.prepare(package) } }
            }
        } else {
            EmptyState(title: state.inventory == nil ? "Homebrew on this Mac" : "Choose a package",
                       message: state.inventory == nil ? "Read inventory to see installed packages and the versions Homebrew reports." : "Select a package to compare versions, read its details or review a change.",
                       symbol: "shippingbox", background: .clear) { EmptyView() }
        }
    }

    private var inventoryFooter: some View {
        HStack(spacing: 12) {
            if let inventory = state.inventory {
                Text(inventory.catalogRefreshedAt.map { "Catalog refreshed " + $0.formatted(date: .abbreviated, time: .shortened) }
                     ?? "Catalog freshness unknown").lineLimit(1)
            }
            Spacer(minLength: 8)
            if store.status?.sandboxed == false {
                if state.installations.contains(where: { $0 != state.selectedInstallation }) {
                    installationPicker
                } else if let installation = state.selectedInstallation, state.inventory == nil {
                    Label(installation.rawValue, systemImage: "externaldrive")
                        .accessibilityLabel("Selected Homebrew installation \(installation.rawValue)")
                }
            }
            if let inventory = state.inventory {
                Button { showingInstallation = true } label: { Label("Installation info", systemImage: "info.circle") }
                    .buttonStyle(.borderless)
                    .popover(isPresented: $showingInstallation) {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Homebrew installation").font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
                            Text(inventory.executable).font(EbbTheme.mono).textSelection(.enabled)
                            Text("Inventory read " + inventory.readAt.formatted(date: .abbreviated, time: .shortened))
                                .font(EbbTheme.body).foregroundStyle(EbbTheme.secondary)
                        }.padding(20).frame(width: 350, alignment: .leading)
                    }
            }
        }.font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).padding(.horizontal, 18).frame(height: 40)
    }

    private var installationPicker: some View {
        Menu {
            ForEach(state.installations) { installation in
                Button {
                    showingInstallation = false
                    Task { if allowed { await state.switchInstallation(installation) } }
                } label: {
                    if installation == state.selectedInstallation { Label(installation.rawValue, systemImage: "checkmark") }
                    else { Text(installation.rawValue) }
                }
            }
        } label: {
            Label(state.selectedInstallation?.rawValue ?? "Choose installation…", systemImage: "externaldrive")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .accessibilityLabel("Homebrew installation")
        .accessibilityValue(state.selectedInstallation?.rawValue ?? "Choose installation")
        .disabled(!allowed || state.isRunning || state.review != nil)
    }

    private func canChange(_ package: BrewPackage, from executable: String?) -> Bool {
        allowed && state.inventory?.executable == executable && !state.inventoryNeedsRefresh &&
            state.selected?.id == package.id && state.installedPackage(package.id) == package
    }
}
