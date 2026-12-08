import EbbCore
import SwiftUI

struct PlanTrashContents: View {
    let item: PlanItem
    let query: String

    var body: some View {
        let entries = item.trashContents
        let matching = entries.indices.filter { query.isEmpty || entries[$0].name.localizedStandardContains(query) }
        let kept = matching.filter { entries[$0].keptReason != nil }
        let removal = item.blocked == nil ? matching.filter { entries[$0].keptReason == nil } : []
        LazyVStack(alignment: .leading, spacing: 0) {
            if matching.isEmpty {
                Text("No matching items").font(EbbTheme.body).foregroundStyle(EbbTheme.secondary)
                    .padding(.vertical, 14)
            }
            rows("Staying in Trash", indices: item.blocked == nil ? kept : matching)
            rows("Planned permanent removal", indices: removal)
        }
    }

    @ViewBuilder private func rows(_ title: String, indices: [Int]) -> some View {
        if !indices.isEmpty {
            Section {
                ForEach(indices, id: \.self) { index in
                    row(item.trashContents[index])
                }
            } header: {
                HStack(spacing: 8) {
                    Text(title)
                    Text(indices.count.formatted()).monospacedDigit().foregroundStyle(EbbTheme.secondary)
                }
                .font(EbbTheme.caption.weight(.semibold))
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                .background(EbbTheme.raised)
            }
        }
    }

    private func row(_ entry: TrashReviewEntry) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: entry.folder ? "folder" : "doc")
                .foregroundStyle(EbbTheme.secondary)
                .frame(width: 16)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.name).font(EbbTheme.body).lineLimit(2).truncationMode(.middle)
                    .textSelection(.enabled).help(entry.name)
                    .accessibilityHint(entry.folder ? "Folder and its contents" : "Item")
                if let reason = entry.keptReason {
                    Text(reason).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 10).padding(.vertical, 9)
        .overlay(alignment: .bottom) { WorkspaceDivider() }
    }
}
