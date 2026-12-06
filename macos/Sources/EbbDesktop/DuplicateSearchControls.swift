import EbbCore
import SwiftUI

struct DuplicateSearchControls: View {
    @ObservedObject var store: EbbStore
    @ObservedObject var choices: DuplicateChoices
    @Binding var minimum: Int
    let search: DuplicateSearchActions
    private var root: String? { store.duplicateContextRoot }
    private var path: String? { store.duplicateSearchPath }
    var body: some View {
        HStack(spacing: 18) {
            HStack(spacing: 8) {
                Text("Search in").font(.system(size: 12, weight: .medium)).foregroundStyle(EbbTheme.secondary).fixedSize()
                HStack(spacing: 8) {
                    Button { Task { await store.chooseDuplicateFolder() } } label: {
                        Label(path.map(DiskFormat.locationName) ?? "Choose a folder…", systemImage: "folder")
                            .lineLimit(1).truncationMode(.middle)
                    }.help(path ?? "Choose a local folder to find identical files")
                        .disabled(store.client == nil || !store.supportsFolderDuplicates && root == nil || store.working || choices.choosingFolder)
                    if store.status?.last != nil && (choices.independentFolder != nil || choices.scope(for: root) != nil) {
                        Button("Use disk scan") { Task { await store.useDiskScanForDuplicates() } }.buttonStyle(.borderless)
                            .fixedSize().disabled(store.working)
                    }
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            Divider().frame(height: 24)
            DuplicateSearchTarget(store: store, choices: choices, minimum: $minimum)
            searchAction
        }.frame(height: 38).padding(.horizontal, 24).padding(.bottom, 12)
    }

    @ViewBuilder private var searchAction: some View {
        if store.folderDuplicateSearch.isBusy {
            let stopping = store.folderDuplicateSearch.phase.isCancelling
            actionButton(stopping ? "Stopping…" : "Stop search") { Task { await store.stopDuplicates() } }
                .disabled(stopping)
        } else if store.busyAction == "Starting duplicate search…" {
            actionButton("Starting…") {}.disabled(true)
        } else if store.duplicateRunning {
            actionButton(store.busyAction == "Stopping duplicate search…" ? "Stopping…" : "Stop search") { Task { await store.stopDuplicates() } }
                .disabled(store.busyAction != nil)
        } else {
            actionButton(search.title, tone: .primary) {
                if let command = search.primary { Task { await store.runDuplicateSearch(command) } }
            }.disabled(store.working || choices.choosingFolder || search.primary == nil)
                .help(search.primary.map { $0.selection.path + " · " + $0.selection.target.detail }
                    ?? "Choose an available search location and target.")
        }
    }

    private func actionButton(_ title: String, tone: EbbButtonStyle.Tone = .secondary, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                Text("Search with options").hidden().accessibilityHidden(true)
                Text(title)
            }.lineLimit(1).fixedSize(horizontal: true, vertical: false)
        }.buttonStyle(EbbButtonStyle(tone: tone))
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityLabel(title)
    }
}
