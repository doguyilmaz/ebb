import AppKit
import EbbRuntime
import SwiftUI

struct BackgroundItemRow: View {
    let item: BackgroundItem
    let reveal: (String) -> Void

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: item.scope == .systemDaemons ? "gearshape.2" : "app.connected.to.app.below.fill")
                .font(.system(size: 21)).foregroundStyle(EbbTheme.tide).frame(width: 30).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(item.title).font(.system(size: 15, weight: .semibold)).lineLimit(1)
                if item.label != item.title {
                    Text(item.label).font(.system(size: 12)).foregroundStyle(EbbTheme.muted).lineLimit(1).truncationMode(.middle)
                }
            }.frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
                .help(item.label + "\n" + (item.executable ?? "No executable path to verify") + "\n" + item.path)
            Text(item.scope.title).font(.system(size: 12)).foregroundStyle(EbbTheme.muted).frame(width: 110, alignment: .leading)
            Label(item.status.title, systemImage: item.status.needsReview ? "exclamationmark.circle" : item.status == .targetFound ? "checkmark.circle" : "questionmark.circle")
                .font(.system(size: 12)).foregroundStyle(item.status.needsReview ? EbbTheme.orange : EbbTheme.muted)
                .frame(width: 148, alignment: .leading)
            Button { reveal(item.path) } label: { Image(systemName: "arrow.up.forward.square") }
                .buttonStyle(.borderless).help("Show configuration in Finder").accessibilityLabel("Show \(item.label) in Finder")
        }.foregroundStyle(EbbTheme.ink).padding(.horizontal, 20).frame(maxWidth: .infinity, maxHeight: .infinity)
            .contextMenu {
                Button("Show configuration in Finder") { reveal(item.path) }
                Button("Copy configuration location") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(item.path, forType: .string) }
                if let executable = item.executable {
                    Button("Copy target") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(executable, forType: .string) }
                }
            }
    }
}
