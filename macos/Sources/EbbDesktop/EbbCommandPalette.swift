import EbbCore
import SwiftUI

struct EbbCommandPalette: View {
    @ObservedObject var store: EbbStore
    @StateObject private var state = PaletteSearchState()

    private var commands: [PaletteCommand] {
        PaletteCatalog.commands(in: store, disks: state.disks, query: state.query) + state.files.map { item in
            PaletteCommand(id: "path:" + item.path, title: item.name, symbol: item.kind == "dir" ? "folder" : "doc",
                hint: item.path, group: .files, destination: .file(item))
        }
    }

    var body: some View {
        let choices = commands
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass").foregroundStyle(EbbTheme.muted)
                    .frame(width: 20).accessibilityHidden(true)
                PaletteSearchInput(text: $state.query, submit: chooseCurrent, move: move, cancel: close)
                    .frame(height: 32)
                Group {
                    if state.searching, store.status?.last != nil { ProgressView().controlSize(.small) }
                    else { Color.clear.accessibilityHidden(true) }
                }.frame(width: 16, height: 18)
            }.padding(.horizontal, 18).padding(.vertical, 12)
            Divider()
            ZStack {
                PaletteResultsList(commands: choices, selectedID: state.selection(in: choices),
                    select: { state.selectedID = $0 }, choose: choose, cancel: close)
                if choices.isEmpty {
                    VStack(spacing: 8) {
                        Text(state.error != nil ? "File search is unavailable" : state.searching && store.status?.last != nil ? "Searching scanned files…" : "No matching tasks or files")
                            .font(.system(size: 16, weight: .medium))
                        Text("Try an app task, a file name or a page.")
                            .font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                    }.allowsHitTesting(false)
                }
            }.frame(height: 420)
            Divider()
            HStack(spacing: 10) {
                Text(footer).lineLimit(1).truncationMode(.middle)
                    .help(state.error ?? "File results come from the last completed scan")
                Spacer(minLength: 8)
                Text("↑↓ choose   ↩ open   esc close").fixedSize()
            }.font(.system(size: 12)).foregroundStyle(EbbTheme.muted).padding(.horizontal, 18).frame(height: 36)
        }.frame(width: 640).foregroundStyle(EbbTheme.ink).background(EbbTheme.panel)
            .task { await state.loadDisks(client: store.client) }
            .task(id: state.query) { await state.search(client: store.client, hasScan: store.status?.last != nil) }
    }

    private var footer: String {
        if state.error != nil { return "File search unavailable. Tasks are still available." }
        if store.status?.last == nil { return "Scan a folder to search its files" }
        if !state.files.isEmpty { return "\(state.files.count) file \(state.files.count == 1 ? "match" : "matches") shown · Last scan" }
        return "Tasks · Files from your last scan"
    }

    private func move(_ direction: Int) { state.move(direction, in: commands) }
    private func close() { store.showCommands = false }
    private func chooseCurrent() { if let id = state.selection(in: commands) { choose(id) } }
    private func choose(_ id: String) {
        guard let command = commands.first(where: { $0.id == id }) else { return }
        store.choosePaletteCommand(command.destination)
    }
}
