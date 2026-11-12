import EbbCore
import SwiftUI

struct DashboardMapView: View {
    @ObservedObject var store: EbbStore
    let snapshot: Meta
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        EbbCard {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Scanned folders").font(.system(size: 14, weight: .semibold))
                    Text("Click a folder to open its map").font(.system(size: 11)).foregroundStyle(EbbTheme.muted)
                }
                Spacer()
                Text(DiskFormat.bytes(snapshot.scanned)).font(.system(size: 12, weight: .medium)).monospacedDigit().foregroundStyle(EbbTheme.muted)
                Button { Task { await store.openFolder(snapshot.root) } } label: { Image(systemName: "arrow.up.right") }.buttonStyle(.borderless).foregroundStyle(EbbTheme.blue).accessibilityLabel("Open full folder map")
            }
            if let root = store.overviewSlice?.root {
                NativeDiskMap(configuration: DiskMapConfiguration(root: root, base: snapshot.root, mode: .treemap, unique: false, age: false, now: DiskFormat.timestamp(snapshot.time), canGoUp: false, reduceMotion: reduceMotion), open: { path in Task { await store.openFolder(path) } }, select: store.togglePath, inspect: { path in
                    Task {
                        await store.openFolder(URL(fileURLWithPath: path).deletingLastPathComponent().path)
                        store.exploreState.inspectedPath = path
                    }
                }).frame(height: 205)
            } else { ProgressView().frame(maxWidth: .infinity).frame(height: 205) }
        }
    }
}
