import SwiftUI

struct PreferencesProtectionPane: View {
    @ObservedObject var state: PreferencesState
    let folderIssue: String?
    let chooseFolder: () -> Void
    @State private var editingPatterns = false

    var body: some View {
        let patterns = state.protectionPatterns
        let rows = ProtectionDraftRow.rows(saved: state.baseline?.protect ?? [], draft: patterns)
        let draftPatterns = Set(patterns)
        return PreferenceSection(title: "Folders to keep", symbol: "lock.shield", fillHeight: true) {
            Text(folderIssue ?? guidance)
                .foregroundStyle(folderIssue == nil ? EbbTheme.secondary : EbbTheme.warning)
                .lineLimit(2).frame(height: 34, alignment: .topLeading)
            HStack(spacing: 12) {
                Button("Add a folder…", action: chooseFolder).buttonStyle(EbbButtonStyle())
                Spacer(minLength: 8)
                Button(editingPatterns ? "Show folders" : "Edit patterns") { editingPatterns.toggle() }
                    .buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
            }
            WorkspaceDivider()
            Group {
                if editingPatterns {
                    PreferencePatternEditor(text: $state.protect)
                        .background(EbbTheme.paper, in: RoundedRectangle(cornerRadius: 8))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(EbbTheme.line, lineWidth: 0.5))
                        .accessibilityLabel("Folders excluded from cleanup")
                } else if rows.isEmpty {
                    VStack(spacing: 9) {
                        let loaded = state.baseline != nil
                        Image(systemName: loaded ? "folder.badge.plus" : "lock.shield").font(.system(size: 24)).foregroundStyle(EbbTheme.tide)
                            .accessibilityHidden(true)
                        Text(loaded ? "No folder rules" : "Saved rules haven’t loaded").font(.system(size: 15, weight: .medium))
                        if loaded { Text("Choose a folder or pick a common location.").foregroundStyle(EbbTheme.secondary) }
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ruleList(rows)
                }
            }.frame(maxHeight: .infinity)
            WorkspaceDivider()
            HStack(spacing: 10) {
                Text("Common folders").foregroundStyle(EbbTheme.secondary)
                ForEach(["Documents", "Desktop", "Pictures", "Movies", "Music"], id: \.self) { name in
                    let pattern = "~/" + name + "/**"
                    let inDraft = draftPatterns.contains(pattern)
                    Button(name) { state.addProtection(pattern) }.buttonStyle(.borderless)
                        .disabled(inDraft).accessibilityLabel(inDraft ? "\(name) already in draft" : "Add \(name)")
                }
            }.font(.system(size: 13))
        }
    }

    private var guidance: String {
        if editingPatterns { return "One path or pattern per line. Edits apply after you save." }
        if state.newerSettings != nil { return "Saved rules changed elsewhere. Review your draft before saving." }
        return "Saved rules keep matching files out of cleanup plans. Edits apply after you save."
    }

    private func ruleList(_ rows: [ProtectionDraftRow]) -> some View {
        ScrollViewReader { scroll in
            WorkspaceScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(rows) { row in
                        VStack(spacing: 0) {
                            ruleRow(row)
                            if row.id != rows.last?.id { WorkspaceDivider() }
                        }
                    }
                }
            }
            .onChange(of: rows.prefix { $0.state != .saved }.map(\.id)) { pending in
                if let first = pending.first { scroll.scrollTo(first, anchor: .top) }
            }
        }
    }

    private func ruleRow(_ row: ProtectionDraftRow) -> some View {
        let rule = ProtectionRule(pattern: row.pattern)
        let location = rule.folderPath ?? row.pattern
        return HStack(spacing: 14) {
            Image(systemName: rule.folderPath == nil ? "text.alignleft" : "folder")
                .font(.system(size: 18)).foregroundStyle(EbbTheme.tide).frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(rule.title).font(.system(size: 15, weight: .medium)).lineLimit(1)
                Text(location).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    .lineLimit(1).truncationMode(.middle).help(location).textSelection(.enabled)
            }.frame(maxWidth: .infinity, alignment: .leading)
            rowStatus(row.state).fixedSize()
            Group {
                if row.state == .pendingRemoval {
                    Color.clear.accessibilityHidden(true)
                } else {
                    Button { state.removeProtection(row.pattern) } label: { Image(systemName: "minus.circle") }
                        .buttonStyle(.borderless).accessibilityLabel("Remove rule for " + rule.title)
                        .help("Remove this rule from your draft. Files are not changed.")
                }
            }.frame(width: 24)
        }.padding(.horizontal, 4).frame(height: 60)
    }

    private func rowStatus(_ status: ProtectionDraftRow.State) -> some View {
        let text: String
        let color: Color
        switch status {
        case .saved:
            text = state.newerSettings == nil ? "Saved" : "Previously saved"
            color = EbbTheme.secondary
        case .pendingAddition:
            text = "Pending addition"
            color = EbbTheme.tide
        case .pendingRemoval:
            text = "Pending removal"
            color = EbbTheme.warning
        }
        return Text(text).font(EbbTheme.caption.weight(.medium)).foregroundStyle(color)
    }
}
