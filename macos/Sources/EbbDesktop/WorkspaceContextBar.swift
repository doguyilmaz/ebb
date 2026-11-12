import SwiftUI

struct WorkspaceContextBar: View {
    @ObservedObject var store: EbbStore
    private var root: String { store.status?.last?.root ?? store.status?.defaultRoot ?? "" }
    private var name: String { root == "/" || root.isEmpty ? "This Mac" : URL(fileURLWithPath: root).lastPathComponent }

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: "internaldrive").font(.system(size: 23, weight: .regular)).foregroundStyle(EbbTheme.muted)
            VStack(alignment: .leading, spacing: 4) {
                Text(name).font(.system(size: 16, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                if let last = store.status?.last {
                    Text("Last scan \(DiskFormat.date(last.time))").font(.system(size: 13)).foregroundStyle(EbbTheme.muted).lineLimit(1)
                } else { Text("Choose where to look for space.").font(.system(size: 13)).foregroundStyle(EbbTheme.muted) }
            }.help(root)
            Spacer(minLength: 20)
            Button { Task { await store.browseForScan() } } label: { Label("Choose folder…", systemImage: "folder") }
                .controlSize(.large).disabled(store.working)
            if !store.scanRunning {
                Button { Task { await store.scan(root: store.status?.last?.root) } } label: { Label(store.status?.last == nil ? "Scan this Mac" : "Scan again", systemImage: "viewfinder") }
                    .buttonStyle(.borderedProminent).controlSize(.large).tint(EbbTheme.tide).disabled(store.working)
            }
        }.padding(.horizontal, 26).padding(.vertical, 16)
            .background(EbbTheme.panel.opacity(0.35))
            .overlay(alignment: .bottom) { Rectangle().fill(EbbTheme.line.opacity(0.5)).frame(height: 0.5) }
    }
}
