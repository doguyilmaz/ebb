import EbbCore
import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct InstalledAppsView: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: InstalledAppsState
    @ObservedObject private var updates: AppUpdatesState
    @StateObject private var activity: AppActivity
    @State private var dropTarget = false
    @State private var exporting = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(store: EbbStore, activity: AppActivity? = nil) {
        self.store = store; state = store.appsState; updates = store.appUpdates
        _activity = StateObject(wrappedValue: activity ?? AppActivity())
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 20) {
                EbbPageHeading(title: "Apps", subtitle: state.page == .library ? "Your apps and their files, ready to review." : "Review updates for apps managed by Homebrew.")
                Spacer(minLength: 0)
                Picker("Apps view", selection: Binding(get: { state.page }, set: { store.showAppsPage($0) })) {
                    Text("Library").tag(AppsPage.library)
                    Text("Updates" + (updates.hasInventory && updates.reportedCount > 0 ? " · \(updates.reportedCount)" : "")).tag(AppsPage.updates)
                }.labelsHidden().pickerStyle(.segmented).frame(width: 240)
            }.frame(height: 58).padding(.horizontal, 24).padding(.top, 14).padding(.bottom, 10)
            Divider().opacity(0.5)
            ZStack {
                libraryPane.opacity(state.page == .library ? 1 : 0)
                    .allowsHitTesting(state.page == .library).disabled(state.page != .library).accessibilityHidden(state.page != .library)
                if state.page == .updates { AppUpdatesView(store: store) }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 14).stroke(EbbTheme.tide, lineWidth: 2).padding(12).opacity(dropTarget ? 1 : 0)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: dropTarget).allowsHitTesting(false)
        }
        .onDrop(of: [UTType.fileURL], isTargeted: $dropTarget) { providers in
            ApplicationDropReceiver.receive(providers) { [weak store] result in
                switch result {
                case .success(let url): store?.openApplication(url)
                case .failure(let error): store?.error = error.localizedDescription
                }
            }
        }
        .onAppear { chooseInitialApp() }
        .task(id: state.page) { if store.client != nil { await store.load() } }
        .task(id: state.selectedPath) {
            guard state.page == .library, let entry = state.listing.entry(at: state.selectedPath), case .live(let app) = entry else { return }
            store.inspectApplication(app)
        }
    }

    private var libraryPane: some View {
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
                Spacer(minLength: 20)
                if state.usesLiveCatalogue {
                    Button { Task { await store.refreshAppLibrary() } } label: { Image(systemName: "arrow.clockwise") }
                        .buttonStyle(.borderless).help("Refresh app library").accessibilityLabel("Refresh app library").disabled(store.loading || store.working)
                }
                Button("Choose app…") { Task { await store.chooseApplication() } }.fixedSize().disabled(state.choosingApplication)
                Menu(exporting ? "Exporting…" : "Export…") {
                    ForEach(AppExportFormat.allCases, id: \.self) { format in
                        Button(format.title) { Task { await export(format, entries: listed) } }
                    }
                    if state.usesLiveCatalogue, store.status?.last != nil {
                        Divider()
                        ForEach(AppExportFormat.allCases, id: \.self) { format in
                            Button("Last disk scan · " + format.title) { Task { await export(format, entries: listed, fromScan: true) } }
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
                        EbbSearchField(prompt: "Find an app", text: $state.filter).padding(.horizontal, 16).padding(.top, 16)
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
                        InstalledAppsList(listing: listing, running: activity.runningPaths, selection: Binding(get: { selected?.path }, set: { state.selectedPath = $0 }))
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
        }
    }

    private func chooseInitialApp() {
        if state.selectedPath == nil { state.selectedPath = state.listing.entries.first?.path }
    }

    private func export(_ format: AppExportFormat, entries: [ApplicationLibraryEntry], fromScan: Bool = false) async {
        guard !exporting else { return }
        exporting = true
        defer { exporting = false }
        let scan = store.status?.last
        let client = store.client
        let catalogue = (state.usesLiveCatalogue ? state.catalogue : nil).map { catalogue in
            ApplicationCatalogue(apps: entries.compactMap { if case .live(let app) = $0 { app } else { nil } }, locations: catalogue.locations, complete: catalogue.complete, issues: catalogue.issues)
        }
        let report = store.appInspection.phase.displayed?.observation
        let panel = NSSavePanel()
        panel.allowedContentTypes = format == .csv ? [.commaSeparatedText] : [.json]
        panel.nameFieldStringValue = "ebb-apps." + format.rawValue
        panel.prompt = "Export"
        panel.message = fromScan || catalogue == nil ? "Applications and related file measurements from the last disk scan." : "Visible apps and their locations. Unchecked sizes are left blank."
        guard await panel.begin() == .OK, let url = panel.url else { return }
        do {
            if fromScan, let client {
                let response: AppsResponse = try await client.get("/apps")
                guard store.client === client else { throw CancellationError() }
                try await AppInventoryExporter.shared.write(apps: response.apps, scan: scan, format: format, to: url)
            } else if let catalogue {
                try await AppInventoryExporter.shared.write(catalogue: catalogue, inspection: report, format: format, to: url)
            } else {
                let apps = entries.compactMap { if case .scanned(let app) = $0 { app } else { nil } }
                try await AppInventoryExporter.shared.write(apps: apps, scan: scan, format: format, to: url)
            }
        }
        catch { store.error = error.localizedDescription }
    }
}
