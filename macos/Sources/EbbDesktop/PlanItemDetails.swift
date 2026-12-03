import AppKit
import EbbCore
import SwiftUI

struct PlanItemDetails: View {
    let item: PlanItem
    var unprocessed = false
    var reviewing = true
    var keeperRecordIsConsistent = true
    var spellings: [FilePathKey: String] = [:]
    let onClose: () -> Void
    @FocusState private var backFocused: Bool
    @State private var query = ""

    var body: some View {
        let presentation = PlanItemPresentation(item: item, keeperRecordIsConsistent: keeperRecordIsConsistent)
        let keeper = reviewing && !unprocessed && item.action.kind == "trash" && item.blocked == nil
            ? presentation.keeperPath : nil
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                Button(action: onClose) { Label("Back to items", systemImage: "chevron.left") }
                    .focused($backFocused)
                Text(presentation.title).font(EbbTheme.heading).lineLimit(1).truncationMode(.middle)
                    .help(presentation.title).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if keeper == nil, !item.path.isEmpty {
                    Button(item.path.hasPrefix("/") ? "Copy location" : "Copy target") {
                        copyLocation(item.path)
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
                        fields(presentation, keeper: keeper).id("detail")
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

    private func fields(_ presentation: PlanItemPresentation, keeper: String?) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if spellings[FilePathKey(path: item.path)] != nil {
                Text("Two or more locations in this review look identical. Their stored paths differ.")
                    .font(EbbTheme.body).foregroundStyle(EbbTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let keeper {
                VStack(alignment: .leading, spacing: 0) {
                    copyRow(keeper, kept: true)
                    WorkspaceDivider()
                    copyRow(item.path, kept: false)
                }
                .background(RoundedRectangle(cornerRadius: 12).fill(EbbTheme.panel))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(EbbTheme.line))
                HStack(spacing: 10) {
                    EbbBadge(text: item.safety)
                    Text("You can restore the moved copy from Trash.").foregroundStyle(EbbTheme.secondary)
                }.font(EbbTheme.caption)
            } else {
                HStack(spacing: 10) {
                    Text(unprocessed ? "Not processed" : presentation.actionTitle).font(EbbTheme.heading)
                    Text(unprocessed ? "Prepare a new review to include this item." : presentation.actionEffect)
                        .foregroundStyle(EbbTheme.secondary)
                    EbbBadge(text: item.safety)
                }.accessibilityElement(children: .combine)
            }
            let details = keeper == nil ? presentation.detailFields : presentation.additionalFields
            ForEach(Array(details.enumerated()), id: \.offset) { _, field in
                VStack(alignment: .leading, spacing: 4) {
                    Text(field.0).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    Text(field.1).font(field.0 == "Command" ? .system(size: 14, design: .monospaced) : .system(size: 14))
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                    if field.0 == "Location" || field.0 == "Selected keeper" {
                        pathSpelling(field.1)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func copyRow(_ path: String, kept: Bool) -> some View {
        let label = kept ? "Keep in place" : "Move to Trash"
        let copyLabel = kept ? "Copy kept file location" : "Copy Trash target location"
        return HStack(alignment: .top, spacing: 14) {
            Image(systemName: kept ? "checkmark.circle.fill" : "trash")
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(kept ? EbbTheme.tide : EbbTheme.warning)
                .frame(width: 24, height: 24).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text(label).font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
                Text(verbatim: path).font(EbbTheme.body).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                pathSpelling(path)
            }.frame(maxWidth: .infinity, alignment: .leading)
            Button { copyLocation(path) } label: {
                Image(systemName: "doc.on.doc").frame(width: 24, height: 24)
            }.buttonStyle(.borderless).help(copyLabel).accessibilityLabel(copyLabel)
        }.padding(16)
    }

    @ViewBuilder private func pathSpelling(_ path: String) -> some View {
        if let label = spellings[FilePathKey(path: path)] {
            PlanPathSpelling(path: path, label: label)
        } else if path.utf8.contains(where: { $0 >= 128 }) {
            DisclosureGroup("Inspect path spelling") { PlanPathSpelling(path: path, label: nil) }
                .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
        }
    }

    private func copyLocation(_ path: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(path, forType: .string)
    }
}
