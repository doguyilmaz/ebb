import EbbCore
import SwiftUI

struct EbbCommandPalette: View {
    @ObservedObject var store: EbbStore
    @State private var query = ""
    @State private var found: [FileItem] = []
    @State private var disks: [MountedDisk] = []
    @State private var searching = false
    @State private var searchError: String?
    @State private var active = 0
    @FocusState private var focused: Bool

    private var commands: [PaletteCommand] {
        var result = SidebarSection.allCases.map { section in
            PaletteCommand(id: section.rawValue, title: section.rawValue, symbol: section.symbol) { store.section = section }
        }
        result += [
            PaletteCommand(id: "help", title: "Help and Full Disk Access", symbol: "questionmark.circle") { store.showHelp = true },
            PaletteCommand(id: "scan", title: "Check for changes", symbol: "arrow.clockwise", hint: "Changed folders only") {
                Task { await store.scan(root: store.status?.last?.root, full: false) }
            },
            PaletteCommand(id: "full", title: "Scan everything again", symbol: "internaldrive", hint: "Every folder") {
                Task { await store.scan(root: store.status?.last?.root, full: true) }
            },
            PaletteCommand(id: "choose", title: "Scan a folder…", symbol: "folder.badge.plus") { Task { await store.browseForScan() } },
        ]
        result += WorkspaceQuickAction.allCases.map { action in
            PaletteCommand(id: "action:" + action.rawValue, title: action.title, symbol: action.symbol) { action.perform(in: store) }
        }
        result += disks.filter { $0.path != store.status?.last?.root }.map { disk in
            PaletteCommand(id: "disk:\(disk.path)", title: "Scan \(disk.name)", symbol: "externaldrive", hint: "\(DiskFormat.bytes(disk.free)) free") {
                Task { await store.scan(root: disk.path) }
            }
        }
        result += store.presets.filter { $0.bytes > 0 }.map { preset in
            PaletteCommand(id: "preset:\(preset.id)", title: "Review: \(preset.title)", symbol: "checklist", hint: DiskFormat.bytes(preset.bytes)) {
                Task { await store.plan(.init(preset: preset.id, source: "ui")) }
            }
        }
        if !query.isEmpty { result = result.filter { $0.title.localizedCaseInsensitiveContains(query) } }
        result += found.map { item in
            PaletteCommand(id: "path:\(item.path)", title: item.name, symbol: item.kind == "dir" ? "folder" : "doc", hint: item.path) {
                Task {
                    await store.openFolder(item.kind == "dir" ? item.path : URL(fileURLWithPath: item.path).deletingLastPathComponent().path)
                    if item.kind != "dir" { store.exploreState.inspectedPath = item.path }
                }
            }
        }
        return result
    }

    var body: some View {
        let choices = commands
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(EbbTheme.muted)
                TextField("Go to, find a folder or clean…", text: $query).textFieldStyle(.plain).focused($focused)
                    .onSubmit { choose(active) }
                if searching { ProgressView().controlSize(.mini) }
                Text("esc").font(EbbTheme.mono(10)).foregroundStyle(EbbTheme.muted)
            }.padding(16)
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 2) {
                        ForEach(Array(choices.enumerated()), id: \.element.id) { index, command in
                            Button { choose(index) } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: command.symbol).frame(width: 18)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(command.title).lineLimit(1)
                                        if !command.hint.isEmpty { Text(command.hint).font(EbbTheme.body(10)).foregroundStyle(EbbTheme.muted).lineLimit(1).truncationMode(.middle) }
                                    }
                                    Spacer()
                                    if active == index { Image(systemName: "arrow.turn.down.left").foregroundStyle(EbbTheme.muted) }
                                }.padding(10).contentShape(Rectangle())
                                    .background(active == index ? EbbTheme.selected : .clear).clipShape(RoundedRectangle(cornerRadius: 7))
                            }.buttonStyle(.plain).id(index)
                        }
                        if choices.isEmpty { Text("Nothing matches").foregroundStyle(EbbTheme.muted).padding(20) }
                        if let searchError { Text(searchError).foregroundStyle(EbbTheme.orange).font(EbbTheme.body(11)).padding(10) }
                    }.padding(6).id(query)
                }.frame(height: 410).onChange(of: active) { index in proxy.scrollTo(index) }
            }
        }.frame(width: 480).font(EbbTheme.body()).foregroundStyle(EbbTheme.ink).background(EbbTheme.panel)
            .onAppear { focused = true }.onExitCommand { store.showCommands = false }
            .onMoveCommand { direction in
                if direction == .down { active = min(max(0, commands.count - 1), active + 1) }
                if direction == .up { active = max(0, active - 1) }
            }
            .task { if let client = store.client { disks = (try? await client.get("/volumes")) ?? [] } }
            .task(id: query) { await search() }
    }

    private func choose(_ index: Int) {
        guard commands.indices.contains(index) else { return }
        let command = commands[index]
        store.showCommands = false
        command.run()
    }

    private func search() async {
        active = 0
        found = []
        searchError = nil
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard term.count > 1, let client = store.client else { searching = false; return }
        searching = true
        defer { if !Task.isCancelled { searching = false } }
        do {
            let response: SearchResponse = try await client.get(DiskFormat.query("/search", ["q": term, "limit": "30"]))
            if !Task.isCancelled { found = response.items }
        } catch { if !Task.isCancelled { searchError = error.localizedDescription } }
    }
}
