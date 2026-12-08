import AppKit
import SwiftUI

struct BrowseHiddenSelectionPopover: View {
    let paths: FilePathSet
    let countAtOpen: Int
    @ObservedObject var input: WindowKeyboardInput.State
    let uncheck: (String) -> Void
    let close: () -> Void
    @State private var query = ""
    @FocusState private var focusedPath: FilePathKey?
    @FocusState private var doneFocused: Bool

    var body: some View {
        let filter = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = paths.keys.filter { filter.isEmpty || $0.path.localizedStandardContains(filter) }.sorted()
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Checked outside this list").font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
                    Text("Review selection will also include these paths.")
                        .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                }
                Spacer(minLength: 12)
                Button(action: close) {
                    Text("Done").font(EbbTheme.caption.weight(.medium))
                        .padding(.horizontal, 7).frame(height: 25)
                }.buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 6, focused: input.usesKeyboard && doneFocused))
                    .focused($doneFocused).modifier(QuietFocusStyle())
                    .foregroundStyle(EbbTheme.tide).accessibilityIdentifier("browse.hidden-selection.done")
            }
            if countAtOpen > 6 {
                EbbSearchField(prompt: "Find a checked path", text: $query)
            }
            WorkspaceDivider()
            if matches.isEmpty {
                Text(paths.isEmpty ? "No checked items outside this list." : "No checked paths match the search.")
                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            } else {
                WorkspaceScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(matches, id: \.self, content: row)
                    }.padding(.trailing, 12)
                }
            }
        }
        .frame(height: 66 + CGFloat(min(5, max(1, countAtOpen))) * 49 + (countAtOpen > 6 ? 38 : 0))
        .padding(16).frame(width: 472)
        .foregroundStyle(EbbTheme.ink).background(EbbTheme.paper)
        .background(WindowKeyboardInput(state: input).frame(width: 0, height: 0).accessibilityHidden(true))
    }

    private func row(_ key: FilePathKey) -> some View {
        let path = key.path
        let name = DiskFormat.locationName(path)
        return VStack(spacing: 0) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(name).font(EbbTheme.body.weight(.medium))
                    Text(path).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                }
                .lineLimit(1).truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(name).accessibilityValue(path).help(path)
                .contextMenu {
                    Button("Copy location") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(path, forType: .string)
                    }
                }
                Button("Uncheck") { uncheck(path) }
                    .font(EbbTheme.caption.weight(.medium))
                    .padding(.horizontal, 7).frame(height: 25)
                    .buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 6, focused: input.usesKeyboard && focusedPath == key))
                    .focused($focusedPath, equals: key).modifier(QuietFocusStyle())
                    .foregroundStyle(EbbTheme.tide)
                    .accessibilityLabel("Uncheck " + name)
                    .accessibilityHint(path)
            }.frame(height: 48)
            WorkspaceDivider()
        }
    }
}
