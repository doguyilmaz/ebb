import EbbCore
import SwiftUI

struct InstalledAppsLibraryPane: View {
    @ObservedObject var store: EbbStore
    @ObservedObject var state: InstalledAppsState
    @ObservedObject var activity: AppActivity
    let freshness: AppLibraryFreshnessState
    let exporting: Bool
    let export: (AppExportFormat, [ApplicationLibraryEntry], Bool) -> Void
    @State private var showsLibraryDetails = false
    @State private var showsInstallerSearch = false
    @StateObject private var loadingGate = DelayedLoadingGate()
    var body: some View {
        let listing = state.listing
        let listed = listing.entries
        let selected = state.entry(at: state.selectedPath) ?? (state.reviewDestination == nil ? listed.first : nil)
        let outsideResults = selected.map { listing.row(for: $0.path) == nil } ?? false
        return HStack(spacing: 0) {
            VStack(spacing: 0) {
                VStack(spacing: 12) {
                    HStack(spacing: 8) {
                        EbbSearchField(prompt: "Find an app", text: $state.filter)
                            .help("Search by app name or bundle identifier, or paste a folder or app path.")
                        Picker("App library layout", selection: $state.layout) {
                            ForEach(AppLibraryLayout.allCases) { Text($0.title).tag($0) }
                        }.labelsHidden().pickerStyle(.segmented).frame(width: 102)
                    }.padding(.horizontal, 18).padding(.top, 16)
                    HStack {
                        Text("\(listed.count) \(listed.count == 1 ? "app" : "apps")").foregroundStyle(EbbTheme.muted)
                        Spacer()
                        librarySource
                        if state.usesLiveCatalogue, let catalogue = state.catalogue {
                            LibraryStatusButton(catalogue: catalogue, freshness: freshness, chosenPaths: state.chosenPaths,
                                                showingDetails: $showsLibraryDetails)
                        }
                        if !state.usesLiveCatalogue {
                            Picker("Sort", selection: $state.sort) {
                                Text("Size").tag("total")
                                Text("Library data").tag("library")
                                Text("Name").tag("name")
                            }.labelsHidden().frame(width: 110)
                        }
                    }.font(.system(size: 13)).padding(.horizontal, 18)
                    InspectedAppsBrowser(inspection: store.appInspection, listing: listing, running: activity.runningPaths, selection: Binding(get: { selected?.path }, set: {
                        showsInstallerSearch = false
                        state.selectApp($0)
                    }), context: state.listContext, isLive: state.usesLiveCatalogue, layout: state.layout,
                        position: state.layout == .list ? state.listPosition : state.gridPosition)
                        .disabled(store.loading)
                }.frame(maxHeight: .infinity)
                WorkspaceDivider()
                libraryControls(listed: listed, outsideResults: outsideResults)
            }.frame(width: AppWorkspaceMetrics.libraryWidth)
            WorkspaceDivider(axis: .vertical)
            Group {
                if let selected {
                    switch selected {
                    case .scanned(let app): InstalledAppDetail(store: store, activity: activity, app: app).id(FilePathKey(path: app.path))
                    case .live(let app): LiveInstalledAppDetail(store: store, activity: activity, app: app).id(FilePathKey(path: app.path))
                    }
                } else if let destination = state.unavailableReviewDestination {
                    reviewDestinationUnavailable(destination)
                } else if state.filter.isEmpty && store.loading && !loadingGate.isVisible {
                    Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    EmptyState(title: state.filter.isEmpty ? (store.loading ? "Reading applications…" : "Choose an app to get started") : "No matching apps",
                        message: state.filter.isEmpty ? "Choose an app or drop it into this window to review its files. Apps in the last disk scan are also available from the library menu." : "Try another app name, bundle identifier or folder path.", symbol: "square.grid.2x2") {
                        if !state.filter.isEmpty {
                            Button("Clear search") { state.filter = "" }
                        } else if !store.supportsDirectAppInspection || state.showsDiskScan {
                            Button("Scan this Mac") { Task { await store.scan(full: true) } }.disabled(store.working)
                        }
                    }
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
                .disabled(installerSearchVisible).accessibilityHidden(installerSearchVisible)
                .overlay {
                    if installerSearchVisible {
                        AppInstallerDiscoveryPanel(session: state.installerDiscovery, known: Set(state.catalogue?.apps.map(\.path) ?? [])) {
                            showsInstallerSearch = false
                        } open: { app in
                            if store.openInstallerApplication(app) { showsInstallerSearch = false }
                        }
                    }
                }
        }
            .onChange(of: state.page) { _ in
                showsLibraryDetails = false
                showsInstallerSearch = false
            }
            .onChange(of: store.client.map(ObjectIdentifier.init)) { _ in showsInstallerSearch = false }
            .onAppear { loadingGate.update(loading: store.loading && listed.isEmpty) }
            .onChange(of: store.loading) { loadingGate.update(loading: $0 && listed.isEmpty) }
            .onChange(of: listed.isEmpty) { loadingGate.update(loading: store.loading && $0) }
    }

    private var canFindInstallerApps: Bool {
        store.supportsDirectAppInspection && store.status?.sandboxed == false && store.client != nil
    }

    private var installerSearchVisible: Bool { showsInstallerSearch && canFindInstallerApps && state.page == .library }

    private func reviewDestinationUnavailable(_ destination: InstalledAppsState.ReviewDestination) -> some View {
        EmptyState(title: "Reviewed installation unavailable", message: "Choose an app in the library to open its own file check.",
                   symbol: "app.dashed") {
            VStack(spacing: 6) {
                Text(destination.name).font(EbbTheme.heading).lineLimit(1).truncationMode(.middle)
                Text(destination.path).font(EbbTheme.mono).foregroundStyle(EbbTheme.secondary)
                    .lineLimit(3).truncationMode(.middle).textSelection(.enabled).help(destination.path)
            }.frame(maxWidth: 450)
            if state.usesLiveCatalogue {
                Button(store.loading ? "Refreshing library…" : "Refresh library") {
                    Task { await store.load(force: true) }
                }.disabled(store.loading || store.working || store.client == nil)
            }
        }
    }

    @ViewBuilder private var librarySource: some View {
        if store.supportsDirectAppInspection {
            Menu {
                Button("Live app library") { store.showLiveAppLibrary() }
                Button("Disk scan · size inventory") { Task { await store.showScannedAppInventory() } }
                    .disabled(store.status?.last == nil || store.working)
                if canFindInstallerApps {
                    Divider()
                    Button("Find apps from installers…") { showsInstallerSearch = true }
                }
            } label: {
                Text(state.usesLiveCatalogue ? "Live library" : "Disk scan")
            }.menuStyle(.borderlessButton).fixedSize().font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                .accessibilityLabel("App library source")
        } else { Text("Disk scan").foregroundStyle(EbbTheme.muted) }
    }

    private func libraryControls(listed: [ApplicationLibraryEntry], outsideResults: Bool) -> some View {
        let canExportLastScan = state.usesLiveCatalogue && store.status?.last != nil
        return HStack(spacing: 12) {
            Button("Choose app…") { Task { await store.chooseApplication() } }
                .buttonStyle(.bordered).controlSize(.large)
                .disabled(state.choosingApplication)
            Menu(exporting ? "Exporting…" : "Export…") {
                ForEach(AppExportFormat.allCases, id: \.self) { format in
                    Button(format.title) { export(format, listed, false) }.disabled(listed.isEmpty)
                }
                if canExportLastScan {
                    Divider()
                    ForEach(AppExportFormat.allCases, id: \.self) { format in
                        Button("Last disk scan · " + format.title) { export(format, listed, true) }
                    }
                }
            }.frame(width: 102).disabled(exporting || (listed.isEmpty && !canExportLastScan))
            Spacer(minLength: 0)
            if state.usesLiveCatalogue {
                LibraryRefreshButton(store: store, freshness: freshness)
                    .disabled(store.loading || store.working || store.reviewPlan != nil || state.choosingApplication)
            }
        }.controlSize(.large).padding(.horizontal, 18)
            .frame(height: AppWorkspaceMetrics.footerHeight).background(EbbTheme.panel)
            .overlay(alignment: .bottomLeading) {
                if outsideResults {
                    HStack(spacing: 8) {
                        Text("Open app is outside results").foregroundStyle(EbbTheme.secondary).lineLimit(1)
                        Button("Clear search") { state.filter = "" }.buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
                            .help("Clear app search and show the app that is open.")
                    }.font(EbbTheme.caption).padding(.horizontal, 18).padding(.bottom, 8)
                }
            }
    }
}

private struct LibraryStatusButton: View {
    let catalogue: ApplicationCatalogue
    @ObservedObject var freshness: AppLibraryFreshnessState
    let chosenPaths: [String]
    @Binding var showingDetails: Bool

    var body: some View {
        let warning = freshness.phase.needsAttention || !catalogue.complete
        Button { showingDetails = true } label: {
            ZStack {
                Image(systemName: warning ? "exclamationmark.circle" : "info.circle")
                    .opacity(freshness.phase.isWorking ? 0 : 1)
                if freshness.phase.isWorking { ProgressView().controlSize(.small) }
            }.frame(width: 18, height: 18)
        }.buttonStyle(.borderless)
            .foregroundStyle(warning ? EbbTheme.orange : EbbTheme.secondary)
            .accessibilityLabel("App library status and locations").help("App library status and locations")
            .popover(isPresented: $showingDetails) {
                AppLibraryStatusPopover(catalogue: catalogue, freshness: freshness, chosenPaths: chosenPaths)
            }
    }
}

private struct LibraryRefreshButton: View {
    let store: EbbStore
    @ObservedObject var freshness: AppLibraryFreshnessState

    var body: some View {
        Button {
            guard let client = store.client else { return }
            let paths = store.appsState.chosenPaths
            Task {
                await freshness.refreshManually { try await store.refreshLiveAppLibrary(client: client, paths: paths) }
            }
        } label: { Image(systemName: "arrow.clockwise") }
            .buttonStyle(.borderless).help("Refresh app library").accessibilityLabel("Refresh app library")
            .disabled(freshness.phase.isWorking)
    }
}
