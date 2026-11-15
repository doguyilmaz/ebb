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

    private var visible: [InstalledApp] {
        store.apps.filter { state.filter.isEmpty || $0.name.localizedCaseInsensitiveContains(state.filter) || $0.bundleId.localizedCaseInsensitiveContains(state.filter) }.sorted {
            if state.sort == "name" { return $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            if state.sort == "library", $0.leftoverBytes != $1.leftoverBytes { return $0.leftoverBytes > $1.leftoverBytes }
            if $0.bytes + $0.leftoverBytes != $1.bytes + $1.leftoverBytes { return $0.bytes + $0.leftoverBytes > $1.bytes + $1.leftoverBytes }
            return $0.path < $1.path
        }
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
        .onChange(of: store.apps.map(\.path)) { _ in chooseInitialApp() }
        .task(id: state.page) { if store.client != nil { await store.load() } }
    }

    private var libraryPane: some View {
        let listed = visible
        let selected = listed.first { $0.path == state.selectedPath } ?? listed.first
        return VStack(spacing: 0) {
            HStack {
                Text("\(store.apps.count) in this scan").font(.system(size: 14)).foregroundStyle(EbbTheme.muted)
                Spacer(minLength: 20)
                Button("Choose app…") { Task { await store.chooseApplication() } }.fixedSize().disabled(state.choosingApplication)
                Menu(exporting ? "Exporting…" : "Export…") {
                    ForEach(AppExportFormat.allCases, id: \.self) { format in
                        Button(format.title) { Task { await export(format, apps: listed) } }
                    }
                }.frame(width: 100).disabled(exporting || listed.isEmpty)
            }.padding(.horizontal, 22).frame(height: 48)
            if store.apps.isEmpty {
                EmptyState(title: store.loading ? "Reading applications…" : "Include your apps in a scan", message: "Scan a folder containing apps, your home folder for personal apps and Library data, or this Mac for /Applications.", symbol: "square.grid.2x2") {
                    Button("Scan this Mac") { Task { await store.scan(full: true) } }.disabled(store.working)
                }
            } else {
                HStack(spacing: 0) {
                    VStack(spacing: 12) {
                        EbbSearchField(prompt: "Find an app", text: $state.filter).padding(.horizontal, 16).padding(.top, 16)
                        HStack {
                            Text("\(listed.count) \(listed.count == 1 ? "app" : "apps")").foregroundStyle(EbbTheme.muted)
                            Spacer()
                            Picker("Sort", selection: $state.sort) {
                                Text("Size").tag("total")
                                Text("Library data").tag("library")
                                Text("Name").tag("name")
                            }.labelsHidden().frame(width: 130)
                        }.font(.system(size: 13)).padding(.horizontal, 18)
                        InstalledAppsList(apps: listed, running: activity.runningPaths, selection: Binding(get: { selected?.path }, set: { state.selectedPath = $0 }))
                            .disabled(store.loading)
                    }.frame(width: 330)
                    Divider()
                    if let selected {
                        InstalledAppDetail(store: store, activity: activity, app: selected).id(selected.path)
                    } else {
                        EmptyState(title: "No matching apps", message: "Try a different name or bundle identifier.", symbol: "magnifyingglass") { EmptyView() }
                    }
                }.background(EbbTheme.panel.opacity(0.35))
            }
        }
    }

    private func chooseInitialApp() {
        if state.selectedPath == nil { state.selectedPath = visible.first?.path }
    }

    private func export(_ format: AppExportFormat, apps: [InstalledApp]) async {
        guard !exporting else { return }
        exporting = true
        defer { exporting = false }
        let scan = store.status?.last
        let panel = NSSavePanel()
        panel.allowedContentTypes = format == .csv ? [.commaSeparatedText] : [.json]
        panel.nameFieldStringValue = "ebb-apps." + format.rawValue
        panel.prompt = "Export"
        panel.message = format == .csv ? "One row per visible app, including its location and size." : "Visible apps and their related file locations from this scan."
        guard await panel.begin() == .OK, let url = panel.url else { return }
        do { try await AppInventoryExporter.shared.write(apps: apps, scan: scan, format: format, to: url) }
        catch { store.error = error.localizedDescription }
    }
}
