import SwiftUI

struct ActivityView: View {
    @ObservedObject var store: EbbStore

    private var undone: Set<String> {
        Set(store.operations.filter { $0.action == "undo" && $0.result == "done" }.map { String($0.id.dropFirst("undo-".count)) })
    }

    var body: some View {
        VStack(spacing: 0) {
            EbbPageHeading(title: "Removed files", subtitle: "Your cleanup history. Put trashed items back when you need them.").padding(22)
            if store.operations.isEmpty && !store.loading {
                EmptyState(title: "Nothing cleaned yet", message: "Your cleanup receipts will appear here. Items moved to the Trash can be restored from this view.", symbol: "arrow.uturn.backward") { EmptyView() }
            } else {
                WorkspaceScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(store.operations) { operation in
                            HStack(alignment: .top, spacing: 17) {
                                Image(systemName: operation.action == "undo" ? "arrow.uturn.backward" : "arrow.down.right")
                                    .font(.system(size: 15)).foregroundStyle(EbbTheme.orange).frame(width: 25).padding(.top, 6)
                                VStack(alignment: .leading, spacing: 9) {
                                    HStack {
                                        Text(operation.action == "undo" ? "Put back" : operation.action.capitalized).font(EbbTheme.strong(16))
                                        EbbBadge(text: operation.result, color: operation.result == "done" ? EbbTheme.green : EbbTheme.orange)
                                        Spacer()
                                        Text(DiskFormat.bytes(operation.bytes)).font(EbbTheme.number(17))
                                    }
                                    Text(operation.path).font(EbbTheme.mono(12)).lineLimit(2).textSelection(.enabled)
                                    HStack {
                                        Text(DiskFormat.date(operation.time)).font(EbbTheme.body(13)).foregroundStyle(EbbTheme.muted)
                                        Spacer()
                                        if operation.action == "trash" && operation.result == "done" && !undone.contains(operation.id) {
                                            if let identity = operation.trashIdentity, !identity.isEmpty {
                                                Button("Put back ↩") { Task { await store.undo(operation) } }.disabled(store.working)
                                            } else if let trash = operation.trashUrl {
                                                Button("Show in Trash") { store.reveal(trash) }
                                                    .help("Restore this older item in Finder. Its receipt has no file identity.")
                                            }
                                        }
                                        if undone.contains(operation.id) { EbbBadge(text: "Restored") }
                                    }
                                    if let error = operation.error, !error.isEmpty {
                                        Text(error).font(EbbTheme.body(13)).foregroundStyle(EbbTheme.orange)
                                    }
                                    if let issue = operation.logError, !issue.isEmpty {
                                        Text(operation.action == "undo" ? "File restored · history receipt not saved" : "History receipt not saved")
                                            .font(EbbTheme.body(13)).foregroundStyle(EbbTheme.orange).help(issue)
                                    }
                                }
                            }.padding(.vertical, 20)
                                .overlay(alignment: .bottom) { Rectangle().fill(EbbTheme.line).frame(height: 1) }
                        }
                    }.padding(.horizontal, 30)
                }
            }
        }
    }
}
