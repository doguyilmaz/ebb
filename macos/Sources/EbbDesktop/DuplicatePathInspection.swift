import EbbCore
import SwiftUI

struct DuplicatePathInspection: View {
    let group: DuplicateGroup
    let reveal: ((String) -> Void)?
    let skipped: Bool
    let canSkip: Bool
    let skip: () -> Void
    @State private var expandedEntries = Set<Int>()

    static func spelling(of path: String) -> String {
        let literal = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789/._~-")
        return path.addingPercentEncoding(withAllowedCharacters: literal) ?? path
    }

    var body: some View {
        Text("Some paths in this match look identical. ebb can’t safely choose between them for removal.")
            .font(EbbTheme.body).foregroundStyle(EbbTheme.secondary)
            .fixedSize(horizontal: false, vertical: true)
        if skipped {
            Label("Left out of review", systemImage: "checkmark.circle").font(EbbTheme.caption)
        } else {
            Button("Leave this match out of review", action: skip)
                .buttonStyle(EbbButtonStyle(tone: .secondary)).disabled(!canSkip)
        }
        WorkspaceDivider()
        WorkspaceScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(group.copies.indices, id: \.self) { index in
                    let path = group.copies[index].path
                    HStack(alignment: .firstTextBaseline, spacing: 16) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(path).font(EbbTheme.body).textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                            Button {
                                if !expandedEntries.insert(index).inserted { expandedEntries.remove(index) }
                            } label: {
                                Text(expandedEntries.contains(index) ? "Hide path spelling" : "Inspect path spelling")
                            }.font(EbbTheme.caption).buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
                            if expandedEntries.contains(index) {
                                let spelling = Self.spelling(of: path)
                                Text(verbatim: spelling)
                                    .font(EbbTheme.mono).textSelection(.enabled)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .accessibilityLabel("UTF-8 spelling of entry \(index + 1): " + spelling)
                            }
                        }.frame(maxWidth: .infinity, alignment: .leading)
                        Button("Show in Finder") { reveal?(path) }
                            .buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
                            .fixedSize().disabled(reveal == nil)
                            .accessibilityLabel("Show entry \(index + 1) in Finder")
                    }.padding(.vertical, 10)
                    if index + 1 < group.copies.count { WorkspaceDivider() }
                }
            }
        }
    }
}
