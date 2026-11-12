import EbbCore
import SwiftUI

struct InstalledAppDetail: View {
    @ObservedObject var store: EbbStore
    @ObservedObject var activity: AppActivity
    let app: InstalledApp
    @State private var selected: Set<String> = []

    private var running: Bool { activity.runningPaths.contains(app.path) }
    private var selectedBytes: UInt64 {
        (selected.contains(app.path) ? app.bytes : 0) + app.leftovers.filter { selected.contains($0.path) }.reduce(0) { $0 + $1.bytes }
    }
    private var removable: Set<String> {
        guard !app.apple else { return [] }
        var paths = Set(app.leftovers.map(\.path)).subtracting(app.sharedPaths)
        if !app.requiresAuthorization { paths.insert(app.path) }
        return paths
    }

    var body: some View {
        VStack(spacing: 0) {
            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    HStack(alignment: .center, spacing: 18) {
                        InstalledAppIcon(path: app.path, name: app.name, size: 72)
                        VStack(alignment: .leading, spacing: 7) {
                            Text(app.name).font(.system(size: 25, weight: .semibold)).fixedSize(horizontal: false, vertical: true)
                            Text([app.version, app.bundleId].compactMap { $0 }.joined(separator: " · "))
                                .font(.system(size: 13)).foregroundStyle(EbbTheme.muted).textSelection(.enabled)
                            if app.apple { EbbBadge(text: "Apple app · kept", color: EbbTheme.blue) }
                            else if running { EbbBadge(text: "Running", color: EbbTheme.green) }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                        VStack(alignment: .trailing, spacing: 6) {
                            Text(DiskFormat.bytes(app.bytes + app.leftoverBytes)).font(EbbTheme.number(26)).monospacedDigit()
                            Text("App + related files").font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                        }
                    }
                    HStack(spacing: 12) {
                        Button("Show in Finder") { store.reveal(app.path) }
                        if running {
                            Button("Quit \(app.name)") { activity.requestQuit(path: app.path) }
                            Text("Quit before removing its files.").font(.system(size: 13)).foregroundStyle(EbbTheme.orange)
                        }
                        Spacer(minLength: 0)
                    }.controlSize(.large)
                    if !store.supportsAppRemovalSelection {
                        HStack(spacing: 12) {
                            Text("App removal needs the updated ebb engine. Restart older ebb apps or the background service, then refresh.").font(.system(size: 14)).fixedSize(horizontal: false, vertical: true)
                            Button("Refresh") { Task { await store.refresh() } }
                        }.padding(14).background(EbbTheme.paleOrange, in: RoundedRectangle(cornerRadius: 10))
                    }
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Text("Review related files").font(.system(size: 16, weight: .semibold))
                            Spacer()
                            Button(selected.isEmpty ? "Select removable" : "Deselect all") { selected = selected.isEmpty ? removable : [] }
                                .buttonStyle(.borderless).disabled(app.apple)
                        }
                        Text("Files are matched by bundle identifier or exact app name within the last scan. Shared containers stay. Nothing moves until you review the plan.")
                            .font(.system(size: 14)).foregroundStyle(EbbTheme.muted).fixedSize(horizontal: false, vertical: true)
                    }
                    AppRemovalFileRow(title: "Application", path: app.path, bytes: app.bytes, symbol: "app.dashed", selected: selection(app.path), locked: app.apple || app.requiresAuthorization, note: app.apple ? "Included with Apple software" : app.requiresAuthorization ? "macOS requires authorization for this bundle. Remove it in Finder; related files can be reviewed here." : nil) { store.reveal(app.path) }
                    ForEach(AppFileGroup.allCases) { group in
                        let targets = app.leftovers.filter { AppFileGroup.containing($0.path) == group }
                        if !targets.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Label(group.rawValue, systemImage: group.symbol).font(.system(size: 14, weight: .semibold))
                                    Spacer()
                                    Text(DiskFormat.bytes(targets.reduce(0) { $0 + $1.bytes })).font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                                }.padding(.bottom, 4)
                                ForEach(targets) { target in
                                    let shared = app.sharedPaths.contains(target.path)
                                    AppRemovalFileRow(title: URL(fileURLWithPath: target.path).lastPathComponent, path: target.path, bytes: target.bytes, symbol: group.symbol, selected: selection(target.path), locked: app.apple || shared, note: shared ? "Shared or group-container data · kept" : nil) { store.reveal(target.path) }
                                }
                            }
                        }
                    }
                    if app.leftovers.isEmpty {
                        Text("No matching Library files were found in this scan. A scan that includes your home folder can find more.")
                            .font(.system(size: 14)).foregroundStyle(EbbTheme.muted)
                    }
                }.padding(26).padding(.trailing, 16)
            }
            Divider()
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("\(selected.count) selected · \(DiskFormat.bytes(selectedBytes))").font(.system(size: 15, weight: .semibold)).monospacedDigit()
                    Text("Move to Trash · restore from Activity").font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                }
                Spacer()
                Button("Review removal…") { Task { await store.plan(.init(app: app.path, appPaths: selected.sorted(), source: "native-apps")) } }
                    .buttonStyle(.borderedProminent).controlSize(.large).tint(EbbTheme.green)
                    .disabled(selected.isEmpty || store.working || running || app.apple || !store.supportsAppRemovalSelection)
            }.padding(22).background(EbbTheme.panel)
        }
        .onAppear { selected = removable }
        .onChange(of: app) { _ in selected.formIntersection(removable) }
    }

    private func selection(_ path: String) -> Binding<Bool> {
        Binding(get: { selected.contains(path) }, set: { value in
            if value { selected.insert(path) } else { selected.remove(path) }
        })
    }
}
