import EbbCore
import SwiftUI

struct InstalledAppsView: View {
    @ObservedObject var store: EbbStore
    @StateObject private var activity = AppActivity()
    @AppStorage("apps.filter") private var filter = ""
    @AppStorage("apps.sort") private var sort = "total"
    @State private var selectedPath: String?

    private var visible: [InstalledApp] {
        store.apps.filter { filter.isEmpty || $0.name.localizedCaseInsensitiveContains(filter) || $0.bundleId.localizedCaseInsensitiveContains(filter) }.sorted {
            if sort == "name" { return $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            if sort == "library", $0.leftoverBytes != $1.leftoverBytes { return $0.leftoverBytes > $1.leftoverBytes }
            if $0.bytes + $0.leftoverBytes != $1.bytes + $1.leftoverBytes { return $0.bytes + $0.leftoverBytes > $1.bytes + $1.leftoverBytes }
            return $0.path < $1.path
        }
    }

    private var selected: InstalledApp? { visible.first { $0.path == selectedPath } ?? visible.first }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                EbbPageHeading(title: "Apps", subtitle: "Applications and their related files. Review what goes; keep what matters.")
                Spacer(minLength: 20)
                Text("\(store.apps.count) in this scan").font(.system(size: 14)).foregroundStyle(EbbTheme.muted)
            }.padding(24)
            if store.apps.isEmpty {
                EmptyState(title: store.loading ? "Reading applications…" : "Include your apps in a scan", message: "Scan your home folder for personal apps and Library data, or scan this Mac to include /Applications.", symbol: "square.grid.2x2") {
                    Button("Scan this Mac") { Task { await store.scan(full: true) } }.disabled(store.working)
                }
            } else {
                HStack(spacing: 0) {
                    VStack(spacing: 12) {
                        EbbSearchField(prompt: "Find an app", text: $filter).padding(.horizontal, 16).padding(.top, 16)
                        HStack {
                            Text("\(visible.count) \(visible.count == 1 ? "app" : "apps")").foregroundStyle(EbbTheme.muted)
                            Spacer()
                            Picker("Sort", selection: $sort) {
                                Text("Size").tag("total")
                                Text("Library data").tag("library")
                                Text("Name").tag("name")
                            }.labelsHidden().frame(width: 130)
                        }.font(.system(size: 13)).padding(.horizontal, 18)
                        List(selection: $selectedPath) {
                            ForEach(visible) { app in
                                InstalledAppRow(app: app, running: activity.runningPaths.contains(app.path))
                                    .tag(app.path).listRowInsets(EdgeInsets(top: 0, leading: 14, bottom: 0, trailing: 18))
                            }
                        }.listStyle(.plain).modifier(EbbListSurface())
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
        .onChange(of: filter) { _ in if !visible.contains(where: { $0.path == selectedPath }) { selectedPath = visible.first?.path } }
        .onChange(of: visible.map(\.path)) { paths in if !paths.contains(selectedPath ?? "") { selectedPath = paths.first } }
        .onAppear { if selectedPath == nil { selectedPath = visible.first?.path } }
    }
}
