import EbbCore
import SwiftUI

struct DuplicateSearchControls: View {
    @ObservedObject var store: EbbStore
    @ObservedObject var choices: DuplicateChoices
    @Binding var minimum: Int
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
                Button(choices.reference(for: root) != nil ? "Find copies" : store.displayedDuplicates?.result == nil ? "Find duplicates" : "Search again") {
                    let requestedPath = path, bytes = UInt64([1, 10, 100].contains(minimum) ? minimum : 10) * 1_000_000
                    let reference = choices.reference(for: root)
                    Task { await store.findDuplicates(minSize: bytes, path: requestedPath, referencePath: reference) }
                }.buttonStyle(EbbButtonStyle(tone: .primary)).disabled(store.working || root == nil || choices.reference(for: root) != nil && !store.duplicateReferenceSupported)
            }
            }.frame(width: 140, height: 38, alignment: .trailing)
        }.frame(height: 38).padding(.horizontal, 24).padding(.bottom, 12)
    }
}
