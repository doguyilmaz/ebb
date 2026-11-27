import AppKit
import SwiftUI

struct PathDetailLocation: View {
    let path: String
    var showsFullPath = false
    var title = "Location"
    var annotation: String? = nil
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 12) {
                Group {
                    if showsFullPath { locationLabel }
                    else { DisclosureGroup(isExpanded: $expanded) { fullPath.padding(.top, 8) } label: { locationLabel } }
                }.frame(maxWidth: .infinity, alignment: .leading)
                Button("Copy location") { copy(to: .general) }
                    .buttonStyle(.borderless).font(EbbTheme.caption).foregroundStyle(EbbTheme.tide)
                    .padding(.top, 3).help("Copy the full recorded path")
                    .accessibilityHint(path)
            }
            if showsFullPath { fullPath }
            else if !expanded {
                Text(path).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    .lineLimit(1).truncationMode(.middle).help(path)
            }
        }
    }

    private var locationLabel: some View {
        HStack(spacing: 9) {
            Text(title).font(EbbTheme.caption.weight(.semibold)).lineLimit(1).truncationMode(.middle)
            if let annotation {
                Text(annotation).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).fixedSize()
            }
        }
    }

    private var fullPath: some View {
        Text(path).font(EbbTheme.mono).textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    func copy(to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        pasteboard.setString(path, forType: .string)
    }
}
