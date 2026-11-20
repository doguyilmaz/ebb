import EbbCore
import SwiftUI

struct AppRemovalFileRow: View {
    let title: String
    let path: String
    let bytes: UInt64
    let symbol: String
    @Binding var selected: Bool
    let locked: Bool
    let note: String?
    let reveal: () -> Void
    @State private var showPath = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Toggle(title, isOn: $selected).labelsHidden().toggleStyle(.checkbox)
                .disabled(locked).accessibilityLabel("Remove \(title)").padding(.top, 3)
            Image(systemName: symbol).font(.system(size: 18)).foregroundStyle(EbbTheme.tide).frame(width: 24).padding(.top, 2)
            VStack(alignment: .leading, spacing: 7) {
                Text(title).font(.system(size: 14, weight: .medium)).lineLimit(2)
                Button(showPath ? "Hide location" : "Show location") { showPath.toggle() }
                    .buttonStyle(.borderless).font(.system(size: 12)).foregroundStyle(EbbTheme.muted)
                if showPath { Text(path).font(.system(size: 12)).foregroundStyle(EbbTheme.muted).lineLimit(3).truncationMode(.middle).textSelection(.enabled) }
                if let note { Text(note).font(.system(size: 13)).foregroundStyle(EbbTheme.orange).fixedSize(horizontal: false, vertical: true) }
            }.frame(maxWidth: .infinity, alignment: .leading)
            Text(DiskFormat.bytes(bytes)).font(.system(size: 14, weight: .medium)).monospacedDigit().fixedSize().padding(.top, 2)
            Button(action: reveal) { Image(systemName: "arrow.up.forward.square") }
                .buttonStyle(.borderless).accessibilityLabel("Show \(title) in Finder").padding(.top, 2)
        }.padding(14).background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 10))
    }
}
