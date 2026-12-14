import EbbRuntime
import SwiftUI

struct LocalModelsView: View {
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
                    Text("Ollama models").font(EbbTheme.title).accessibilityAddTraits(.isHeader)
                    Text("Select models to compare their layers. Manage downloads in Ollama.")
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
                                    Text(verbatim: model.id).lineLimit(1).truncationMode(.middle).help(model.id)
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
                    total("Shared with other models", bytes: usage.shared)
                }
                Text("Each layer counts once. File sizes can differ from the space freed on disk.")
                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
            } else {
                Group {
                    if failed {
                        Text("Some model files are missing, changing or unreadable. Check Ollama and refresh to compare sizes.")
                    } else if inventory != nil {
                        Text("No models found in the default Ollama folder.")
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
            let task = Task.detached(priority: .utility) { try? LocalModelInventory.read() }
            let result = await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
            guard !Task.isCancelled else { return }
            inventory = result
            failed = result == nil
        }
    }

    private func total(_ title: String, bytes: UInt64) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
            Text(DiskFormat.bytes(bytes)).font(EbbTheme.number).monospacedDigit()
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
