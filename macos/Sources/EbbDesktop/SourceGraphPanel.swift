import EbbCore
import SwiftUI

struct SourceGraphPanel: View {
    @ObservedObject var store: EbbStore
    let graph: SourceGraph
    var body: some View {
        WorkspaceScrollView {
            VStack(alignment: .leading, spacing: 18) {
                EbbCard {
                    HStack {
                        Text("Where the space comes from").font(.system(size: 16, weight: .semibold))
                        Spacer()
                        Text(DiskFormat.bytes(graph.total)).font(.system(size: 14)).foregroundStyle(EbbTheme.secondary)
                        ChartExpandButton(chart: .sources) { store.expandedChart = .sources }
                    }
                    Text("Choose a place to explore its files. Hover a group to trace its links.").font(.system(size: 14)).foregroundStyle(EbbTheme.secondary)
                    SourceFlowView(graph: graph) { path in Task { await store.showFolderContents(path) } }
                        .frame(height: max(430, CGFloat((0..<3).map { column in graph.nodes.filter { $0.column == column }.count }.max() ?? 1) * 64 + 50))
                }
                EbbCard {
                    HStack {
                        Text("Owner").frame(maxWidth: .infinity, alignment: .leading)
                        Text("Kind").frame(maxWidth: .infinity, alignment: .leading)
                        Text("Size").frame(width: 110, alignment: .trailing)
                    }.font(.system(size: 14, weight: .semibold))
                    ForEach(Array(graph.links.filter { $0.to.hasPrefix("k:") }.enumerated()), id: \.offset) { _, link in
                        HStack {
                            Text(graph.nodes.first { $0.id == link.from }?.label ?? String(link.from.dropFirst(2))).frame(maxWidth: .infinity, alignment: .leading)
                            Text(EbbCategory.title(String(link.to.dropFirst(2)))).foregroundStyle(EbbTheme.secondary).frame(maxWidth: .infinity, alignment: .leading)
                            Text(DiskFormat.bytes(link.bytes)).monospacedDigit().frame(width: 110, alignment: .trailing)
                        }.font(.system(size: 14)).padding(.vertical, 5)
                    }
                }
            }.padding(22)
        }
    }
}
