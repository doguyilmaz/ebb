import AppKit
import EbbCore
import SwiftUI

struct DuplicateCopyRow: View {
    let copy: DuplicateCopy
    let kept: Bool
    let choose: () -> Void
    let reveal: () -> Void

    private var url: URL { URL(fileURLWithPath: copy.path) }

    var body: some View {
        HStack(spacing: 16) {
            Button(action: choose) {
                Label(kept ? "Keep" : "Keep this", systemImage: kept ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 13, weight: kept ? .semibold : .regular))
                    .foregroundStyle(kept ? EbbTheme.tide : EbbTheme.muted)
                    .frame(width: 94, alignment: .leading).contentShape(Rectangle())
            }.buttonStyle(.plain)
                .accessibilityLabel("Keep \(copy.path)").accessibilityValue(kept ? "Selected" : "Not selected")
            Image(systemName: "doc").font(.system(size: 20)).foregroundStyle(EbbTheme.muted)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(url.lastPathComponent).font(.system(size: 15, weight: .medium))
                    .lineLimit(1).truncationMode(.middle).help(url.lastPathComponent)
                Text(url.deletingLastPathComponent().path).font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                    .lineLimit(1).truncationMode(.middle).textSelection(.enabled).help(copy.path)
            }.frame(maxWidth: .infinity, alignment: .leading)
            Button(action: reveal) { Image(systemName: "arrow.up.forward.square") }
                .buttonStyle(.borderless).help("Show in Finder").accessibilityLabel("Show \(url.lastPathComponent) in Finder")
        }.padding(.horizontal, 20).padding(.vertical, 14)
            .contextMenu {
                Button("Copy location") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(copy.path, forType: .string)
                }
                Button("Show in Finder", action: reveal)
            }
    }
}
