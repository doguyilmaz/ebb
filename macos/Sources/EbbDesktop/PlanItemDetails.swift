import AppKit
import EbbCore
import SwiftUI

struct PlanItemDetails: View {
    let item: PlanItem
    var unprocessed = false
    let onClose: () -> Void
    @FocusState private var backFocused: Bool
    @State private var query = ""

    var body: some View {
        let presentation = PlanItemPresentation(item: item)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                Button(action: onClose) { Label("Back to items", systemImage: "chevron.left") }
                    .focused($backFocused)
                Text(presentation.title).font(EbbTheme.heading).lineLimit(1).truncationMode(.middle)
                    .help(presentation.title).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if !item.path.isEmpty {
                    Button(item.path.hasPrefix("/") ? "Copy location" : "Copy target") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(item.path, forType: .string)
                    }
                }
            }.padding(.horizontal, 24).frame(height: 46)
            WorkspaceDivider()
            if item.trashContents.count > 12 {
                EbbSearchField(prompt: "Find an item in this Trash", text: $query)
                    .frame(width: 250).padding(.horizontal, 24).padding(.top, 12)
            }
            ScrollViewReader { scroll in
                WorkspaceScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        fields(presentation).id("detail")
                        if !item.trashContents.isEmpty {
                            PlanTrashContents(item: item, query: query.trimmingCharacters(in: .whitespacesAndNewlines))
                        }
                    }.padding(24)
                }
                .onChange(of: query) { _ in scroll.scrollTo("detail", anchor: .top) }
            }.frame(maxHeight: .infinity)
        }.foregroundStyle(EbbTheme.ink).background(EbbTheme.paper)
            .onAppear { backFocused = true }
    }

    private func fields(_ presentation: PlanItemPresentation) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Text(unprocessed ? "Not processed" : presentation.actionTitle).font(EbbTheme.heading)
                Text(unprocessed ? "Prepare a new review to include this item." : presentation.actionEffect)
                    .foregroundStyle(EbbTheme.secondary)
                EbbBadge(text: item.safety)
            }.accessibilityElement(children: .combine)
            ForEach(Array(presentation.detailFields.enumerated()), id: \.offset) { _, field in
                VStack(alignment: .leading, spacing: 4) {
                    Text(field.0).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    Text(field.1).font(field.0 == "Command" ? .system(size: 14, design: .monospaced) : .system(size: 14))
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
