import EbbCore
import SwiftUI

struct InstalledAppsLibraryPane: View {
    @ObservedObject var store: EbbStore
    @ObservedObject var state: InstalledAppsState
    @ObservedObject var activity: AppActivity
    @ObservedObject var freshness: AppLibraryFreshnessState
    let exporting: Bool
    let export: (AppExportFormat, [ApplicationLibraryEntry], Bool) -> Void
    @State private var showsLibraryDetails = false
    var body: some View {
        let listing = state.listing
        let listed = listing.entries
        let selected = state.entry(at: state.selectedPath) ?? listed.first
        return VStack(spacing: 0) {
            HStack {
                if store.supportsDirectAppInspection {
                    Menu {
                        Button("Live app library") { store.showLiveAppLibrary() }
                        Button("Disk scan · size inventory") { Task { await store.showScannedAppInventory() } }.disabled(store.status?.last == nil || store.working)
                    } label: {
                        let count = state.usesLiveCatalogue ? state.catalogue?.apps.count ?? 0 : store.apps.count
                        Text("\(count) \(count == 1 ? "app" : "apps") · " + (state.usesLiveCatalogue ? "live library" : "disk scan"))
                    }.menuStyle(.borderlessButton).fixedSize().font(.system(size: 14)).foregroundStyle(EbbTheme.muted)
                } else { Text("\(store.apps.count) in this scan").font(.system(size: 14)).foregroundStyle(EbbTheme.muted) }
                if state.usesLiveCatalogue, let catalogue = state.catalogue {
                    Button { showsLibraryDetails = true } label: {
                        ZStack {
                            Image(systemName: freshness.phase.needsAttention || !catalogue.complete ? "exclamationmark.circle" : "info.circle").opacity(freshness.phase.isWorking ? 0 : 1)
                            if freshness.phase.isWorking { ProgressView().controlSize(.small) }
                        }.frame(width: 18, height: 18)
                    }.buttonStyle(.borderless).foregroundStyle(freshness.phase.needsAttention || !catalogue.complete ? EbbTheme.orange : EbbTheme.secondary)
                        .accessibilityLabel("App library status and locations").help("App library status and locations")
                        .popover(isPresented: $showsLibraryDetails) { AppLibraryStatusPopover(catalogue: catalogue, freshness: freshness, chosenPaths: state.chosenPaths) }
                }
                Spacer(minLength: 20)
                if state.usesLiveCatalogue {
                    Button { Task { await store.refreshAppLibrary() } } label: { Image(systemName: "arrow.clockwise") }
                        .buttonStyle(.borderless).help("Refresh app library").accessibilityLabel("Refresh app library").disabled(store.loading || store.working)
                }
                Button("Choose app…") { Task { await store.chooseApplication() } }.fixedSize().disabled(state.choosingApplication)
                Menu(exporting ? "Exporting…" : "Export…") {
                    ForEach(AppExportFormat.allCases, id: \.self) { format in
                        Button(format.title) { export(format, listed, false) }
                    }
                    if state.usesLiveCatalogue, store.status?.last != nil {
                        Divider()
                        ForEach(AppExportFormat.allCases, id: \.self) { format in
                            Button("Last disk scan · " + format.title) { export(format, listed, true) }
                        }
                    }
                }.frame(width: 100).disabled(exporting || listed.isEmpty)
            }.padding(.horizontal, 22).frame(height: 48)
            if listed.isEmpty && state.filter.isEmpty {
                EmptyState(title: store.loading ? "Reading applications…" : store.supportsDirectAppInspection && !state.showsDiskScan ? "Choose an app to get started" : "Include your apps in a scan", message: store.supportsDirectAppInspection && !state.showsDiskScan ? "Choose an app or drop it into this window to review its files." : "Scan a folder containing apps, your home folder for personal apps and Library data, or this Mac for /Applications.", symbol: "square.grid.2x2") {
                    if store.supportsDirectAppInspection && !state.showsDiskScan {
                        Button("Choose app…") { Task { await store.chooseApplication() } }.disabled(state.choosingApplication)
                    } else { Button("Scan this Mac") { Task { await store.scan(full: true) } }.disabled(store.working) }
                }
            } else {
                HStack(spacing: 0) {
                    VStack(spacing: 12) {
                        HStack(spacing: 8) {
                            EbbSearchField(prompt: "Find an app", text: $state.filter)
                            Picker("App library layout", selection: $state.layout) {
                                ForEach(AppLibraryLayout.allCases) { Text($0.title).tag($0) }
                            }.labelsHidden().pickerStyle(.segmented).frame(width: 102)
                        }.padding(.horizontal, 16).padding(.top, 16)
                        HStack {
                            Text("\(listed.count) \(listed.count == 1 ? "app" : "apps")").foregroundStyle(EbbTheme.muted)
                            Spacer()
                            if !state.usesLiveCatalogue {
                                Picker("Sort", selection: $state.sort) {
                                    Text("Size").tag("total")
                                    Text("Library data").tag("library")
                                    Text("Name").tag("name")
                                }.labelsHidden().frame(width: 130)
                            } else { Text("A–Z").foregroundStyle(EbbTheme.muted) }
                        }.font(.system(size: 13)).padding(.horizontal, 18)
                        InspectedAppsBrowser(inspection: store.appInspection, listing: listing, running: activity.runningPaths, selection: Binding(get: { selected?.path }, set: { state.selectedPath = $0 }), context: state.listContext, isLive: state.usesLiveCatalogue, layout: state.layout)
                            .disabled(store.loading)
                    }.frame(width: 330)
                    Divider()
                    if let selected {
                        switch selected {
                        case .scanned(let app): InstalledAppDetail(store: store, activity: activity, app: app).id(app.path)
                        case .live(let app): LiveInstalledAppDetail(store: store, activity: activity, app: app).id(app.path)
                        }
                    } else {
                        EmptyState(title: "No matching apps", message: "Try a different name or bundle identifier.", symbol: "magnifyingglass") { EmptyView() }
                    }
                }.background(EbbTheme.panel.opacity(0.35))
            }
        }.onChange(of: state.page) { _ in showsLibraryDetails = false }
    }
}
