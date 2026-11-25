import SwiftUI

struct PreferencesProtectionPane: View {
    @ObservedObject var state: PreferencesState
    let folderIssue: String?
    let chooseFolder: () -> Void
    @State private var editingPatterns = false
    var body: some View {
        let patterns = state.protectionPatterns
        return PreferenceSection(title: "Folders to keep", symbol: "lock.shield") {
            Text(folderIssue ?? (editingPatterns ? "One path or pattern per line. Matching files stay out of cleanup plans." : "These rules keep matching files out of cleanup plans. Changes apply after you save."))
                .foregroundStyle(folderIssue == nil ? EbbTheme.secondary : EbbTheme.warning)
                .lineLimit(2).frame(height: 34, alignment: .topLeading)
            Group {
                if editingPatterns {
                    PreferencePatternEditor(text: $state.protect)
                        .background(EbbTheme.paper, in: RoundedRectangle(cornerRadius: 8))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(EbbTheme.line, lineWidth: 0.5))
                        .accessibilityLabel("Folders excluded from cleanup")
                } else if patterns.isEmpty {
                    VStack(spacing: 9) {
                        Image(systemName: "folder.badge.plus").font(.system(size: 24)).foregroundStyle(EbbTheme.tide)
                        Text("Keep a folder out of cleanup").font(.system(size: 15, weight: .medium))
                        Text("Add a folder below, or start with a common location.").foregroundStyle(EbbTheme.secondary)
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    WorkspaceScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(patterns.enumerated()), id: \.offset) { index, pattern in
                                let rule = ProtectionRule(pattern: pattern)
                                HStack(spacing: 14) {
                                    Image(systemName: rule.folderPath == nil ? "text.alignleft" : "folder")
                                        .font(.system(size: 18)).foregroundStyle(EbbTheme.tide).frame(width: 28)
                                        .accessibilityHidden(true)
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(rule.title).font(.system(size: 15, weight: .medium)).lineLimit(1)
                                        let location = rule.folderPath ?? pattern
                                        Text(location).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                                            .lineLimit(1).truncationMode(.middle).help(location).textSelection(.enabled)
                                    }.frame(maxWidth: .infinity, alignment: .leading)
                                    Button { state.removeProtection(pattern) } label: { Image(systemName: "minus.circle") }
                                        .buttonStyle(.borderless).accessibilityLabel("Remove rule for " + rule.title)
                                        .help("Remove this rule from your draft. Files are not changed.")
                                }.padding(.horizontal, 4).frame(height: 60)
                                if index < patterns.count - 1 { WorkspaceDivider() }
                            }
                        }
                    }
                }
            }.frame(height: 184)
            HStack(spacing: 12) {
                Button("Add a folder…", action: chooseFolder)
                Spacer()
                Button(editingPatterns ? "Show folders" : "Edit patterns") { editingPatterns.toggle() }.buttonStyle(.borderless)
            }
            WorkspaceDivider()
            HStack(spacing: 10) {
                Text("Add:").foregroundStyle(EbbTheme.muted)
                ForEach(["Documents", "Desktop", "Pictures", "Movies", "Music"], id: \.self) { name in
                    Button(name) { state.addProtection("~/" + name + "/**") }.buttonStyle(.borderless)
                }
            }.font(.system(size: 13))
        }
    }
}
