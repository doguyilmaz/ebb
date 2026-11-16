import EbbCore
import SwiftUI

struct DuplicateSearchControls: View {
    @ObservedObject var store: EbbStore
    @ObservedObject var choices: DuplicateChoices
    @Binding var minimum: Int
    private var root: String? { store.status?.last?.root }
    private var path: String? { choices.scope(for: root) ?? root }
    var body: some View {
        HStack(spacing: 18) {
            HStack(spacing: 8) {
                Text("Search in").font(.system(size: 12, weight: .medium)).foregroundStyle(EbbTheme.secondary)
                HStack(spacing: 8) {
                    Button { Task { await store.chooseDuplicateFolder() } } label: {
                        Label(path.map(DiskFormat.locationName) ?? "Choose a scan first", systemImage: "folder")
                            .lineLimit(1).truncationMode(.middle)
                    }.help(path ?? "Scan a location to find identical files")
                        .disabled(root == nil || store.working || choices.choosingFolder)
                    if choices.scope(for: root) != nil {
                        Button("Entire scan") { choices.scopePath = nil; choices.scopeRoot = nil }.buttonStyle(.borderless)
                            .disabled(store.working)
                    }
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            DuplicateSearchTarget(store: store, choices: choices, minimum: $minimum)
            HStack(spacing: 12) {
            if store.busyAction == "Starting duplicate search…" {
                ProgressView().controlSize(.small)
                Text("Starting search…").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
            } else if store.duplicateRunning {
                DuplicateSearchProgress(state: store.liveOperations).frame(width: 170)
                Button(store.busyAction == "Stopping duplicate search…" ? "Stopping…" : "Stop search") { Task { await store.stopDuplicates() } }
                    .disabled(store.busyAction != nil)
            } else {
                Button(choices.reference(for: root) != nil ? "Find copies" : store.duplicates?.result == nil ? "Find duplicates" : "Search again") {
                    let requestedPath = path, bytes = UInt64([1, 10, 100].contains(minimum) ? minimum : 10) * 1_000_000
                    let reference = choices.reference(for: root)
                    Task { await store.findDuplicates(minSize: bytes, path: requestedPath, referencePath: reference) }
                }.buttonStyle(EbbButtonStyle(tone: .primary)).disabled(store.working || root == nil || choices.reference(for: root) != nil && !store.supportsReferenceDuplicates)
            }
            }.frame(width: 290, height: 38, alignment: .trailing)
        }.frame(height: 38).padding(.horizontal, 24).padding(.bottom, 12)
    }
}
