import EbbRuntime
import SwiftUI

struct BrewView: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: BrewState
    @State private var showingInstallation = false
    @State private var showingResults = false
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
                Button {
                    Task { if allowed { await state.read() } }
                } label: {
                    Text(inventoryAction).frame(minWidth: 92)
                }
                .disabled(!allowed)
                .buttonStyle(EbbButtonStyle(tone: state.inventoryNeedsRefresh ? .primary : .secondary))
                let installation = state.selectedInstallation
                Button("Refresh catalog…") { Task { if allowed, state.selectedInstallation == installation { await state.prepare(nil) } } }
                    .disabled(!allowed || state.inventoryNeedsRefresh)
            }.padding(.horizontal, 24).frame(height: 78)
            VStack(spacing: 0) {
                BrewOperationStatus(state: state, unavailable: unavailable, showPackage: state.showOperationPackage)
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
        }.onAppear {
            state.acknowledgeResult()
            revealOperationPackage()
        }
            .task(id: store.status?.sandboxed) {
                guard store.status?.sandboxed == false else { return }
                await state.loadInstallations()
            }
            .onChange(of: state.hasUnreadResult) { if $0 { state.acknowledgeResult() } }
            .onChange(of: state.operationRevealRequest) { if $0 != nil { revealOperationPackage() } }
    }

    private var inventoryAction: String {
        if state.needsResultVerification { return "Verify result" }
        return state.inventory == nil ? "Read inventory" : "Read again"
    }

    private func revealOperationPackage() {
        if let request = state.takeOperationRevealRequest() { listRevealRequest = request }
    }

    private var packageList: some View {
        VStack(spacing: 0) {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    EbbSearchField(prompt: "Find a package", text: $state.query)
                    Picker("Show Homebrew packages", selection: $state.filter) {
                        ForEach(BrewFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }.labelsHidden().frame(width: 132)
                }
                BrewUpdateScopeBar(counts: state.updateCounts, selection: state.filter == .updates ? state.updateScope : nil,
                                   earlierInventory: state.isRunning || state.inventoryNeedsRefresh, select: state.showUpdates)
            }.padding(.horizontal, 18).padding(.top, 13).padding(.bottom, 10)
            WorkspaceDivider()
            BrewPackageList(state: state, insetWorkspace: true, revealRequest: listRevealRequest, activity: state.packageActivity)
                .overlay {
                    if state.listing.isEmpty, state.inventory != nil {
                        EmptyState(title: emptyListTitle,
                                   message: emptyListMessage,
                                   symbol: "shippingbox", background: .clear) {
                            if searching {
                                HStack(spacing: 10) {
                                    if state.filter != .all && state.inventory?.packages.isEmpty == false {
                                        Button("Search all installed") { state.filter = .all }
                                    }
                                    Button("Clear search") { state.query = "" }
                                }
                            } else if state.filter == .updates && state.updateScope != .all,
                               (state.updateCounts?.reported ?? 0) > 0 {
                                Button("Show reported updates") { state.showUpdates(.all) }
                            } else if !state.selectedOutsideResults && state.filter != .all && state.inventory?.packages.isEmpty == false {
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
                    if let inventory = state.inventory {
                        Text("\(state.listing.count.formatted()) shown · \(inventory.packages.count.formatted()) installed")
                    }
                    Spacer(minLength: 0)
                }
            }.font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).padding(.horizontal, 18).frame(height: 42)
        }
    }

    private var searching: Bool { !state.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private var emptyListTitle: String {
        if searching && state.filter == .updates { return "No matching updates" }
        if state.inventory?.packages.isEmpty == true { return "No installed packages reported" }
        guard state.filter == .updates, !searching else { return "No matching packages" }
        switch state.updateScope {
        case .all: return "No updates reported"
        case .reviewable: return "No reviewable updates"
        case .needsAttention: return "No updates need attention"
        }
    }

    private var emptyListMessage: String {
        if searching { return "Try another package name or version." }
        if state.inventory?.packages.isEmpty == true { return "Homebrew reported no packages for this installation." }
        if state.filter == .updates && state.updateScope != .all && (state.updateCounts?.reported ?? 0) > 0 {
            return "Other updates are available under Reported."
        }
        return "Choose All installed to see the rest of the inventory."
    }

    @ViewBuilder private var inspector: some View {
        if let package = state.selected {
            let installed = state.installedPackage(package.id) != nil
            let executable = state.inventory?.executable
            BrewPackageInspector(package: package, enabled: allowed, installed: installed, hasInventory: state.inventory != nil, needsRead: state.inventoryNeedsRefresh,
                                 inventoryShowsEarlierRead: state.inventoryShowsEarlierRead, activity: state.packageActivity,
                                 recentChange: state.recentChange(for: package.id),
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
                Text(inventory.catalogRefreshedAt.map { "Catalog refreshed " + DiskFormat.date($0) }
                     ?? "Catalog freshness unknown").lineLimit(1)
            } else {
                Text("Inventory not read").lineLimit(1)
            }
            Spacer(minLength: 8)
            if state.recentResults.count > 1 {
                Button { showingResults = true } label: {
                    Label("Recent results…", systemImage: "clock.arrow.circlepath")
                }
                .buttonStyle(.borderless)
                .foregroundStyle(EbbTheme.tide)
                .sheet(isPresented: $showingResults) {
                    BrewRecentResults(state: state, close: { showingResults = false })
                }
            } else if let change = state.lastPackageChange, state.selected?.id != change.package.id {
                BrewLastPackageChangeButton(change: change) { state.showLastPackageChange(change) }
                    .id(change.id).fixedSize()
            }
            if store.status?.sandboxed == false {
                if state.installations.contains(where: { $0 != state.selectedInstallation }) {
                    installationPicker
                } else if let installation = state.selectedInstallation {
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
                            Text("Inventory read " + DiskFormat.date(inventory.readAt))
                                .font(EbbTheme.body).foregroundStyle(EbbTheme.secondary)
                        }.padding(20).frame(width: 350, alignment: .leading)
                    }
            }
        }.font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).padding(.horizontal, 18).frame(height: 40)
    }

    private var installationPicker: some View {
        let anotherResult = state.installations.contains { $0 != state.selectedInstallation && state.needsResultVerification(in: $0) }
        return Menu {
            ForEach(state.installations) { installation in
                Button {
                    showingInstallation = false
                    Task { if allowed { await state.switchInstallation(installation) } }
                } label: {
                    if installation == state.selectedInstallation { Label(installation.rawValue, systemImage: "checkmark") }
                    else if state.needsResultVerification(in: installation) {
                        Label(installation.rawValue + " · Verify result", systemImage: "exclamationmark.circle")
                    } else { Text(installation.rawValue) }
                }
            }
        } label: {
            HStack(spacing: 6) {
                Label(state.selectedInstallation?.rawValue ?? "Choose installation…", systemImage: "externaldrive")
                if anotherResult {
                    Image(systemName: "exclamationmark.circle").foregroundStyle(EbbTheme.warning).accessibilityHidden(true)
                }
            }
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .accessibilityLabel("Homebrew installation")
        .accessibilityValue(state.selectedInstallation?.rawValue ?? "Choose installation")
        .accessibilityHint(anotherResult ? "Another Homebrew installation has a result to verify." : "")
        .help(anotherResult ? "Another Homebrew installation has a result to verify." : "Choose the Homebrew installation to read.")
        .disabled(!allowed || state.isRunning || state.review != nil)
    }

    private func canChange(_ package: BrewPackage, from executable: String?) -> Bool {
        allowed && state.inventory?.executable == executable && !state.inventoryNeedsRefresh &&
            state.selected?.id == package.id && state.installedPackage(package.id) == package
    }
}
