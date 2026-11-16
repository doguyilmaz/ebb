import EbbCore
import SwiftUI

struct DashboardMapView: View {
    @ObservedObject var store: EbbStore
    let snapshot: Meta
    var expanded = false
    var overviewHeight: CGFloat = 368
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if expanded { EbbCard { content } }
            else { content.padding(24).frame(height: overviewHeight) }
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("What is taking up space").font(.system(size: 17, weight: .semibold))
                    if !expanded { Text("\(snapshot.files.formatted()) files · \(DiskFormat.bytes(snapshot.scanned)) in this scan").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary) }
                }
                Spacer()
                if expanded { Text(DiskFormat.bytes(snapshot.scanned)).font(.system(size: 13, weight: .medium)).monospacedDigit().foregroundStyle(EbbTheme.muted) }
                if !expanded { ChartExpandButton(chart: .overviewMap) { store.expandedChart = .overviewMap } }
                Button { Task { await store.openFolder(snapshot.root) } } label: { Label("Browse", systemImage: "arrow.right") }.buttonStyle(.borderless).foregroundStyle(EbbTheme.tide).accessibilityLabel("Open full folder map")
            }
            if let root = store.overviewSlice?.root {
                SunburstChart(root: root, base: snapshot.root, unique: false, age: false, now: DiskFormat.timestamp(snapshot.time), canGoUp: false, open: { path in Task { await store.openFolder(path) } }, select: store.togglePath, inspect: { path in
                    Task {
                        await store.openFolder(URL(fileURLWithPath: path).deletingLastPathComponent().path)
                        store.exploreState.inspectedPath = path
                    }
                }, escape: expanded ? { store.expandedChart = nil } : nil, showContents: { path in Task { await store.showFolderContents(path) } })
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if store.loading { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
            else {
                VStack(spacing: 10) {
                    Image(systemName: "folder.badge.questionmark").font(.system(size: 30)).foregroundStyle(EbbTheme.muted)
                    Text("Folder map unavailable").font(.system(size: 17, weight: .medium))
                    Text("Open Browse to read this location again.").font(.system(size: 14)).foregroundStyle(EbbTheme.secondary)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if !expanded {
                HStack(spacing: 7) {
                    Image(systemName: "cursorarrow.rays")
                    Text("Choose a folder to look inside")
                    Spacer()
                    Text("On-disk size")
                }.font(.system(size: 13)).foregroundStyle(EbbTheme.muted).frame(height: 20)
            }
        }
    }
}
