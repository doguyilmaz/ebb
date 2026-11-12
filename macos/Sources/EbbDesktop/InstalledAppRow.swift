import EbbCore
import SwiftUI

struct InstalledAppRow: View {
    @ObservedObject var store: EbbStore
    let app: InstalledApp
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                Button { expanded.toggle() } label: {
                    HStack(spacing: 10) {
                        Image(systemName: expanded ? "chevron.down" : "chevron.right").font(.system(size: 10))
                        Text(String(app.name.prefix(1))).font(EbbTheme.strong(15)).frame(width: 32, height: 32).background(EbbTheme.selected).clipShape(RoundedRectangle(cornerRadius: 8))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(app.name).font(EbbTheme.strong(14))
                            Text(app.bundleId + (app.version.map { " · " + $0 } ?? "")).font(EbbTheme.mono(10)).foregroundStyle(EbbTheme.muted).lineLimit(1)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(app.leftovers.isEmpty).accessibilityLabel("Details for \(app.name)")
                if app.apple || app.rootOwned { EbbBadge(text: app.apple ? "Apple" : "System installed") }
                VStack(alignment: .trailing, spacing: 4) {
                    Text(DiskFormat.bytes(app.bytes + app.leftoverBytes)).font(EbbTheme.strong(14)).monospacedDigit()
                    Text("\(DiskFormat.bytes(app.leftoverBytes)) Library data").font(EbbTheme.body(10)).foregroundStyle(EbbTheme.muted)
                }
                Button { store.reveal(app.path) } label: { Image(systemName: "arrow.up.forward.square") }.accessibilityLabel("Show \(app.name) in Finder")
                Button("Review uninstall") { Task { await store.plan(.init(app: app.bundleId, source: "ui")) } }
                    .disabled(store.working || app.apple)
                    .help(app.rootOwned ? "Reviews Library data and explains how to remove the app in Finder." : "Review every item before anything moves.")
            }
            if expanded {
                ForEach(app.leftovers, id: \.path) { target in
                    HStack {
                        Text(target.path).font(EbbTheme.mono(10)).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                        Spacer()
                        Text(DiskFormat.bytes(target.bytes)).font(EbbTheme.body(11)).monospacedDigit()
                        Button { store.reveal(target.path) } label: { Image(systemName: "arrow.up.forward.square") }.accessibilityLabel("Show Library data in Finder")
                    }.padding(.leading, 55)
                }
            }
        }.padding(.vertical, 14).overlay(alignment: .bottom) { Rectangle().fill(EbbTheme.line).frame(height: 1) }
    }
}
