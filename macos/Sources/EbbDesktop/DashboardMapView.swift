import EbbCore
import SwiftUI

struct DashboardMapView: View {
    @ObservedObject var store: EbbStore
    let snapshot: Meta
    var expanded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        EbbCard(minimumHeight: expanded ? nil : 368) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("What is taking up space").font(.system(size: 15, weight: .semibold))
                    if !expanded { Text("Choose a folder to explore it").font(.system(size: 13)).foregroundStyle(EbbTheme.muted) }
                }
                Spacer()
                Text(DiskFormat.bytes(snapshot.scanned)).font(.system(size: 13, weight: .medium)).monospacedDigit().foregroundStyle(EbbTheme.muted)
                if !expanded { ChartExpandButton(chart: .overviewMap) { store.expandedChart = .overviewMap } }
                Button { Task { await store.openFolder(snapshot.root) } } label: { Image(systemName: "arrow.up.right") }.buttonStyle(.borderless).foregroundStyle(EbbTheme.blue).accessibilityLabel("Open full folder map")
            }
            if let root = store.overviewSlice?.root {
                SunburstChart(root: root, base: snapshot.root, unique: false, age: false, now: DiskFormat.timestamp(snapshot.time), canGoUp: false, open: { path in Task { await store.openFolder(path) } }, select: store.togglePath, inspect: { path in
                    Task {
                        await store.openFolder(URL(fileURLWithPath: path).deletingLastPathComponent().path)
                        store.exploreState.inspectedPath = path
                    }
                }, escape: expanded ? { store.expandedChart = nil } : nil, showContents: { path in Task { await store.showFolderContents(path) } })
                    .frame(height: expanded ? nil : 260).frame(maxHeight: expanded ? .infinity : nil)
            } else { ProgressView().frame(maxWidth: .infinity).frame(height: 260) }
        }
    }
}
