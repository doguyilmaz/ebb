import EbbRuntime
import SwiftUI

struct LocalModelsView: View {
    let source: ModelStore
    @Environment(\.dismiss) private var dismiss
    @State private var inventory: LocalModelInventory?
    @State private var selection = Set<String>()
    @State private var failed = false
    @State private var request = UUID()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                ReviewActionMark(symbol: "square.stack.3d.up", tint: EbbTheme.tide)
                VStack(alignment: .leading, spacing: 4) {
                    Text(source.name + (source == .hub ? " revisions" : " models")).font(EbbTheme.title).accessibilityAddTraits(.isHeader)
                    Text("Compare file references in this folder. Nothing will be removed.")
                        .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                }
            }
            WorkspaceDivider()
            if let inventory, !inventory.models.isEmpty {
                WorkspaceScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(inventory.models) { model in
                            Toggle(isOn: Binding(get: { selection.contains(model.id) }, set: { checked in
                                if checked { selection.insert(model.id) } else { selection.remove(model.id) }
                            })) {
                                HStack {
                                    Text(verbatim: displayName(model.id)).lineLimit(1).truncationMode(.middle).help(model.id)
                                    Spacer()
                                    Text(DiskFormat.bytes(model.bytes)).monospacedDigit().fixedSize()
                                }
                            }.toggleStyle(.checkbox).padding(.vertical, 12).padding(.trailing, 14)
                            WorkspaceDivider()
                        }
                    }
                }
                let usage = inventory.usage(for: selection)
                HStack(spacing: 20) {
                    total("Only in selection", bytes: usage.exclusive)
                    total("Shared outside selection", bytes: usage.shared)
                }
                Text("Each referenced file counts once. File sizes can differ from the space freed on disk.")
                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
            } else {
                Group {
                    if failed {
                        Text("Some model files are missing, changing or unreadable. Check the model folder and refresh to compare sizes.")
                    } else if inventory != nil {
                        Text("No models found in the default model folder.")
                    } else {
                        ProgressView("Checking local model records…").controlSize(.small)
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity).foregroundStyle(EbbTheme.secondary)
            }
            WorkspaceDivider()
            HStack {
                Button("Refresh") { request = UUID() }.disabled(inventory == nil && !failed)
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(22).frame(width: 610, height: 458).background(EbbTheme.paper)
        .font(EbbTheme.body).foregroundStyle(EbbTheme.ink).buttonStyle(EbbButtonStyle())
        .task(id: request) {
            inventory = nil
            failed = false
            selection = []
            let task = Task.detached(priority: .utility) { [source] in try? source.read() }
            let result = await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
            guard !Task.isCancelled else { return }
            inventory = result
            failed = result == nil
        }
    }

    private func displayName(_ id: String) -> String {
        guard source == .hub, let separator = id.range(of: " @ ") else { return id }
        return String(id[..<separator.lowerBound]) + " · " + id[separator.upperBound...].prefix(10)
    }

    private func total(_ title: String, bytes: UInt64) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
            Text(DiskFormat.bytes(bytes)).font(EbbTheme.number).monospacedDigit()
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
