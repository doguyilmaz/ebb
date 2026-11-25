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
                Text("Search in").font(.system(size: 12, weight: .medium)).foregroundStyle(EbbTheme.secondary)
                HStack(spacing: 8) {
                    Button { Task { await store.chooseDuplicateFolder() } } label: {
                        Label(path.map(DiskFormat.locationName) ?? "Choose a folder…", systemImage: "folder")
                            .lineLimit(1).truncationMode(.middle)
                    }.help(path ?? "Choose a local folder to find identical files")
                        .disabled(store.client == nil || !store.supportsFolderDuplicates && root == nil || store.working || choices.choosingFolder)
                    if store.status?.last != nil && (choices.independentFolder != nil || choices.scope(for: root) != nil) {
                        Button("Use disk scan") { Task { await store.useDiskScanForDuplicates() } }.buttonStyle(.borderless)
                            .disabled(store.working)
                    }
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            Divider().frame(height: 24)
            DuplicateSearchTarget(store: store, choices: choices, minimum: $minimum)
            HStack(spacing: 12) {
            if store.folderDuplicateSearch.isBusy {
                Button(store.folderDuplicateSearch.phase.isCancelling ? "Stopping…" : "Stop search") { Task { await store.stopDuplicates() } }
                    .disabled(store.folderDuplicateSearch.phase.isCancelling)
            } else if store.busyAction == "Starting duplicate search…" {
                Button("Starting…") {}.disabled(true)
            } else if store.duplicateRunning {
                Button(store.busyAction == "Stopping duplicate search…" ? "Stopping…" : "Stop search") { Task { await store.stopDuplicates() } }
                    .disabled(store.busyAction != nil)
            } else {
                Button(search.title) {
                    if let command = search.primary { Task { await store.runDuplicateSearch(command) } }
                }.buttonStyle(EbbButtonStyle(tone: .primary)).disabled(store.working || choices.choosingFolder || search.primary == nil)
            }
            }.frame(width: 140, height: 38, alignment: .trailing)
        }.frame(height: 38).padding(.horizontal, 24).padding(.bottom, 12)
    }
}
