import EbbCore
import SwiftUI

struct EbbCommandPalette: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: PaletteSearchState
    @State private var retryID = UUID()
    private let taskGroup: QuickActionGroup?

    init(store: EbbStore, state: PaletteSearchState? = nil) {
        self.store = store
        let group = store.commandSearchGroup
        taskGroup = group
        self.state = state ?? (group == nil ? store.paletteSearch : PaletteSearchState(scope: .tasks))
    }

    private var commands: [PaletteCommand] {
        let source = SavedScanSource(store: store)
        return (PaletteCatalog.commands(in: store, disks: state.disks, query: state.query,
            taskGroup: state.scope == .tasks ? taskGroup : nil) + state.files(from: source).map { item in
            PaletteCommand.scannedFile(item, source: source)
        }).filter { state.scope.includes($0.group) }
    }

    private var diskClient: EbbClient? { state.scope.includes(.disks) ? store.client : nil }

    var body: some View {
        let choices = commands
        let source = SavedScanSource(store: store)
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .medium)).foregroundStyle(EbbTheme.tide)
                    .frame(width: 30, height: 30).background(EbbTheme.selected, in: RoundedRectangle(cornerRadius: 8))
                    .accessibilityHidden(true)
                PaletteSearchInput(text: $state.query, submit: { chooseCurrent(in: choices) }, move: { state.move($0, in: choices) }, cancel: close,
                    placeholder: state.scope.placeholder)
                    .frame(height: 32)
                Group {
                    if state.searching, store.status?.last != nil { ProgressView().controlSize(.small) }
                    else { Color.clear.accessibilityHidden(true) }
                }.frame(width: 16, height: 18)
            }.padding(.horizontal, 18).padding(.vertical, 12)
            HStack(spacing: 14) {
                Picker("Search scope", selection: $state.scope) {
                    ForEach(PaletteScope.allCases) { scope in Text(scope.rawValue).tag(scope) }
                }.pickerStyle(.segmented).labelsHidden().frame(width: 340)
                Spacer(minLength: 0)
                if state.scope == .tasks, let taskGroup,
                   state.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Label(taskGroup.rawValue, systemImage: taskGroup.symbol)
                        .font(EbbTheme.caption.weight(.medium)).foregroundStyle(EbbTheme.tide).lineLimit(1)
                        .accessibilityLabel("Suggested tasks for " + taskGroup.rawValue)
                } else if state.scope.searchesFiles, let scan = source.scan {
                    Label(URL(fileURLWithPath: scan.root).lastPathComponent, systemImage: "folder")
                        .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).lineLimit(1).truncationMode(.middle)
                        .help("Last scan folder: " + scan.root).accessibilityLabel("Search files from " + scan.root)
                }
            }.padding(.horizontal, 18).frame(height: 42)
            WorkspaceDivider()
            ZStack {
                PaletteResultsList(commands: choices, selectedID: state.selection(in: choices),
                    select: { state.selectedID = $0 }, choose: { choose($0, in: choices) }, cancel: close)
                if choices.isEmpty {
                    VStack(spacing: 8) {
                        Text(emptyTitle)
                            .font(.system(size: 16, weight: .medium))
                        Text(emptyHint)
                            .font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                        if state.error != nil {
                            Button("Try again") { retryID = UUID() }
                                .buttonStyle(.bordered).padding(.top, 6)
                        } else if state.scope == .files, store.status?.last == nil {
                            Button("Choose a scan location…") { store.choosePaletteCommand(.chooseFolder) }
                                .buttonStyle(.bordered).padding(.top, 6)
                        }
                    }.padding(24)
                }
            }.frame(height: 420).background(EbbTheme.paper)
            WorkspaceDivider()
            HStack(spacing: 10) {
                Text(footer).lineLimit(1).truncationMode(.middle)
                    .help(state.error ?? (state.scope.searchesFiles ? "File results come from the last completed scan" : footer))
                Spacer(minLength: 8)
                HStack(spacing: 10) {
                    keycapHint("↑↓", "choose")
                    keycapHint("↩", "open")
                    keycapHint("esc", "close")
                }.fixedSize()
            }.font(.system(size: 12)).foregroundStyle(EbbTheme.muted).padding(.horizontal, 18).frame(height: 36)
        }.frame(width: 640).foregroundStyle(EbbTheme.ink).modifier(StorageWorkspacePanel())
            .task(id: diskClient.map(ObjectIdentifier.init)) {
                if let client = diskClient { await state.loadDisks(client: client) }
            }
            .task(id: SearchRequest(query: state.query, scope: state.scope, source: source, retry: retryID)) {
                await state.search(source: source)
            }
    }

    private struct SearchRequest: Equatable {
        let query: String
        let scope: PaletteScope
        let source: SavedScanSource
        let retry: UUID
    }

    private var emptyTitle: String {
        if state.error != nil { return "File search is unavailable" }
        if state.scope == .files {
            if store.status?.last == nil { return "Find files in a scanned location" }
            if state.query.trimmingCharacters(in: .whitespacesAndNewlines).count < 2 { return "Search your scanned files" }
            return state.searching ? "Searching scanned files…" : "No matching files"
        }
        if state.searching, store.status?.last != nil { return "Searching scanned files…" }
        return state.scope == .tasks ? "No matching tasks" : state.scope == .places ? "No matching pages or disks" : "No matching tasks or files"
    }

    private var emptyHint: String {
        if state.error != nil { return "Try again, or switch to Tasks to keep exploring." }
        switch state.scope {
        case .all: return "Try a task, a file name or a page."
        case .tasks: return "Try “remove app”, “large files” or “updates”."
        case .places: return "Try “Settings”, “Homebrew” or a disk name."
        case .files:
            if store.status?.last == nil { return "Choose a folder or disk first. Search uses its last completed scan." }
            return state.query.trimmingCharacters(in: .whitespacesAndNewlines).count < 2 ? "Enter at least two characters from a name or location." : "Try a different name or part of its location."
        }
    }

    private var footer: String {
        if state.scope == .tasks { return "Choose a task to review its options" }
        if state.scope == .places { return "Open a page or choose a disk" }
        if state.error != nil { return "File search unavailable. Tasks are still available." }
        if store.status?.last == nil { return "Scan a folder to search its files" }
        let matches = state.files(from: SavedScanSource(store: store)).count
        if matches > 0 { return "\(matches) file \(matches == 1 ? "match" : "matches") from the last scan" }
        if state.scope == .files { return "Files from your last completed scan" }
        return "Tasks · Files from your last scan"
    }

    private func keycapHint(_ key: String, _ label: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(key)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(EbbTheme.secondary)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(EbbTheme.raised, in: RoundedRectangle(cornerRadius: 4))
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(EbbTheme.line, lineWidth: 1))
            Text(label)
        }
    }

    private func close() { store.showCommands = false }
    private func chooseCurrent(in choices: [PaletteCommand]) {
        if let id = state.selection(in: choices) { choose(id, in: choices) }
    }
    private func choose(_ id: String, in choices: [PaletteCommand]) {
        guard let command = choices.first(where: { $0.id == id }) else { return }
        state.selectedID = id
        store.choosePaletteCommand(command.destination)
    }
}
