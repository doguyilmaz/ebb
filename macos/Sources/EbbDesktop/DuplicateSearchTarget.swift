import SwiftUI

struct DuplicateSearchTarget: View {
    @ObservedObject var store: EbbStore
    @ObservedObject var choices: DuplicateChoices
    @Binding var minimum: Int
    private var reference: String? { choices.reference(for: store.duplicateContextRoot) }

    var body: some View {
        HStack(spacing: 10) {
            Menu {
                Button("All duplicates") { choices.clearReference() }
                Button("Copies of a file…") { Task { await store.chooseDuplicateReference() } }
                    .disabled(!store.duplicateReferenceSupported)
                if !store.duplicateReferenceSupported { Text("File matching needs an updated ebb engine") }
            } label: { Text(reference == nil ? "All files" : "One file") }
                .menuStyle(.borderlessButton).fixedSize().accessibilityLabel("Duplicate search target")
            if let reference {
                Button { Task { await store.chooseDuplicateReference() } } label: {
                    Label(URL(fileURLWithPath: reference).lastPathComponent, systemImage: "doc")
                        .lineLimit(1).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading)
                }.disabled(!store.duplicateReferenceSupported).help(reference)
                Button { choices.clearReference() } label: { Image(systemName: "xmark.circle") }
                    .buttonStyle(.borderless).accessibilityLabel("Clear selected file").help("Search all duplicates instead")
            } else {
                Text("At least").font(.system(size: 12, weight: .medium)).foregroundStyle(EbbTheme.secondary).fixedSize()
                Picker("Minimum size", selection: $minimum) {
                    ForEach(DuplicateSearchSelection.minimumOptions, id: \.self) { size in
                        Text(size == 1 ? "1 MiB" : "\(size) MB").tag(size)
                    }
                }.labelsHidden().pickerStyle(.segmented).frame(width: 180)
            }
        }.font(.system(size: 13)).frame(maxWidth: reference == nil ? nil : 365, alignment: .leading)
            .disabled(store.duplicateContextRoot == nil || store.working || choices.choosingFolder || choices.independentFolderDisconnected)
    }
}
