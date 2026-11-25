import AppKit
import SwiftUI

struct PathDetailLocation: View {
    let path: String
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 12) {
                DisclosureGroup(isExpanded: $expanded) {
                    Text(path).font(EbbTheme.mono).textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
                } label: {
                    Text("Location").font(EbbTheme.caption.weight(.semibold))
                }.frame(maxWidth: .infinity, alignment: .leading)
                Button("Copy location") { copy(to: .general) }
                    .buttonStyle(.borderless).font(EbbTheme.caption).foregroundStyle(EbbTheme.tide)
                    .padding(.top, 3).help("Copy the full recorded path")
            }
            if !expanded {
                Text(path).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    .lineLimit(1).truncationMode(.middle).help(path)
            }
        }
    }

    func copy(to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        pasteboard.setString(path, forType: .string)
    }
}
