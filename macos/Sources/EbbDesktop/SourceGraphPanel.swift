import EbbCore
import SwiftUI

struct SourceGraphPanel: View {
    @ObservedObject var store: EbbStore
    let graph: SourceGraph
    var body: some View {
        VStack(spacing:0) {
            HStack {
                VStack(alignment:.leading,spacing:5) {
                    Text("Where the space comes from").font(.system(size:16,weight:.semibold))
                    Text("Select a group to inspect its connections. Double-click a place to explore.").font(.system(size:13)).foregroundStyle(EbbTheme.secondary)
                }
                Spacer(minLength:12)
                VStack(alignment:.trailing,spacing:4) {
                    Text("Mapped storage").font(.system(size:13)).foregroundStyle(EbbTheme.secondary)
                    Text(DiskFormat.bytes(graph.total)).font(.system(size:16,weight:.medium)).monospacedDigit()
                }.help("Storage attributable within this scan. Shared data kept alive outside the scanned folder is excluded.")
                ChartExpandButton(chart:.sources){store.expandedChart = .sources}
            }.padding(.horizontal,22).padding(.vertical,16)
            Divider().opacity(0.5)
            HStack(spacing:0) {
                SourceFlowView(graph:graph,state:store.sourceFlowState){path in Task{await store.showFolderContents(path)}}.padding(12)
                Divider()
                SourceFlowInspector(state:store.sourceFlowState,graph:graph){path in Task{await store.showFolderContents(path)}}.frame(width:326)
            }
        }
    }
}
