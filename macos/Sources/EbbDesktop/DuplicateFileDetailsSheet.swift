import AppKit
import EbbCore
import SwiftUI

struct DuplicateFileDetailsSheet: View {
    struct Selection: Identifiable {
        let id: String
        let kept: DuplicateCopy
        let compared: DuplicateCopy
        let bytes: UInt64
        let disposition: DuplicateCopyDisposition
    }

    let selection: Selection
    let close: () -> Void
    @StateObject private var input = WindowKeyboardInput.State()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Compare file details").font(EbbTheme.title).accessibilityAddTraits(.isHeader)
                Spacer()
                Text("\(DiskFormat.bytes(selection.bytes)) each")
                    .font(EbbTheme.body.weight(.medium)).monospacedDigit()
                    .accessibilityLabel("File size, \(DiskFormat.bytes(selection.bytes)) each")
            }.padding(.horizontal, 24).padding(.vertical, 17)
            WorkspaceDivider()
            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    pair {
                        identity(selection.kept, role: "Kept copy", kept: true)
                    } right: {
                        identity(selection.compared, role: comparedRole)
                    }
                    WorkspaceDivider()
                    Text("Modified · local time").font(EbbTheme.caption.weight(.semibold)).foregroundStyle(EbbTheme.secondary)
                    pair {
                        modified(selection.kept)
                    } right: {
                        modified(selection.compared)
                    }
                    WorkspaceDivider()
                    pair {
                        PathDetailLocation(path: selection.kept.path, showsFullPath: true, showsKeyboardFocus: input.usesKeyboard)
                            .accessibilityElement(children: .contain).accessibilityLabel("Kept copy location")
                    } right: {
                        PathDetailLocation(path: selection.compared.path, showsFullPath: true, showsKeyboardFocus: input.usesKeyboard)
                            .accessibilityElement(children: .contain).accessibilityLabel("Other copy location")
                    }
                }.padding(.horizontal, 24).padding(.vertical, 17)
            }.frame(height: 302)
            WorkspaceDivider()
            HStack {
                Text("Details recorded during the search")
                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                Spacer()
                Button("Done", action: close).keyboardShortcut(.cancelAction)
            }.padding(.horizontal, 24).padding(.vertical, 12)
        }
        .frame(width: 760).background(EbbTheme.panel)
        .background(WindowKeyboardInput(state: input).frame(width: 0, height: 0).accessibilityHidden(true))
        .onAppear {
            input.forwardingWindow = NSApp.keyWindow?.sheetParent ?? NSApp.keyWindow
        }
        .onExitCommand(perform: close)
    }

    private var comparedRole: String {
        selection.disposition == .proposed ? "Selected for review" : selection.disposition.title
    }

    private func pair<Left: View, Right: View>(@ViewBuilder left: () -> Left, @ViewBuilder right: () -> Right) -> some View {
        HStack(alignment: .top, spacing: 24) {
            left().frame(maxWidth: .infinity, alignment: .leading)
            right().frame(maxWidth: .infinity, alignment: .leading)
        }.overlay { WorkspaceDivider(axis: .vertical) }
    }

    private func identity(_ copy: DuplicateCopy, role: String, kept: Bool = false) -> some View {
        let name = URL(fileURLWithPath: copy.path).lastPathComponent
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 7) {
                Image(systemName: kept ? "checkmark.circle.fill" : "doc.on.doc")
                    .frame(width: 16, height: 16).accessibilityHidden(true)
                Text(role)
            }.font(EbbTheme.caption.weight(.semibold)).foregroundStyle(kept ? EbbTheme.tide : EbbTheme.secondary)
            Text(name).font(EbbTheme.heading).lineLimit(2).truncationMode(.middle)
                .help(name).accessibilityAddTraits(.isHeader)
        }
    }

    private func modified(_ copy: DuplicateCopy) -> some View {
        let time = copy.mtime > 0
            ? Date(timeIntervalSince1970: Double(copy.mtime)).formatted(.dateTime.year().month(.abbreviated).day().hour().minute().second())
            : "Unknown"
        return Text(time).font(EbbTheme.body).monospacedDigit().textSelection(.enabled)
            .accessibilityLabel("Modified: \(time)")
    }
}
