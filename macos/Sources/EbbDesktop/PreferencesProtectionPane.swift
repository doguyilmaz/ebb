import SwiftUI

struct PreferencesProtectionPane: View {
    @ObservedObject var state: PreferencesState
    let chooseFolder: () -> Void
    @State private var editingPatterns = false
    var body: some View {
        let patterns = state.protectionPatterns
        return PreferenceSection(title: "Folders to keep", symbol: "lock.shield", tint: EbbTheme.blue) {
            Text(editingPatterns ? "One path or pattern per line. Matching files stay out of cleanup plans." : "These rules keep matching files out of cleanup plans. Changes apply after you save.")
                .foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
            Group {
                if editingPatterns {
                    PreferencePatternEditor(text: $state.protect)
                        .background(EbbTheme.paper, in: RoundedRectangle(cornerRadius: 8))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(EbbTheme.line, lineWidth: 0.5))
                        .accessibilityLabel("Folders excluded from cleanup")
                } else if patterns.isEmpty {
                    VStack(spacing: 9) {
                        Image(systemName: "folder.badge.plus").font(.system(size: 24)).foregroundStyle(EbbTheme.blue)
                        Text("Keep a folder out of cleanup").font(.system(size: 15, weight: .medium))
                        Text("Add a folder below, or start with a common location.").foregroundStyle(EbbTheme.secondary)
                    }.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    WorkspaceScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(patterns.enumerated()), id: \.offset) { index, pattern in
                                let rule = ProtectionRule(pattern: pattern)
                                HStack(spacing: 14) {
                                    Image(systemName: rule.isFolderRule ? "folder" : "text.alignleft").font(.system(size: 20)).foregroundStyle(EbbTheme.blue).frame(width: 28)
                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(rule.title).font(.system(size: 15, weight: .medium)).lineLimit(1)
                                        Text(pattern).font(.system(size: 13, design: .monospaced)).foregroundStyle(EbbTheme.secondary).lineLimit(1).help(pattern)
                                    }.frame(maxWidth: .infinity, alignment: .leading)
                                    Button { state.removeProtection(pattern) } label: { Image(systemName: "minus.circle") }
                                        .buttonStyle(.borderless).accessibilityLabel("Remove rule for " + rule.title)
                                        .help("Remove this rule from your draft. Files are not changed.")
                                }.padding(.horizontal, 4).frame(height: 64)
                                if index < patterns.count - 1 { Divider().opacity(0.6) }
                            }
                        }
                    }
                }
            }.frame(height: 230)
            HStack(spacing: 12) {
                Button("Add a folder…", action: chooseFolder)
                Spacer()
                Button(editingPatterns ? "Show folders" : "Edit patterns") { editingPatterns.toggle() }.buttonStyle(.borderless)
            }
            Divider()
            HStack(spacing: 10) {
                Text("Add:").foregroundStyle(EbbTheme.muted)
                ForEach(["Documents", "Desktop", "Pictures", "Movies", "Music"], id: \.self) { name in
                    Button(name) { state.addProtection("~/" + name + "/**") }.buttonStyle(.borderless)
                }
            }.font(.system(size: 13))
        }
    }
}
