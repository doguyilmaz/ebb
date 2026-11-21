import EbbCore
import SwiftUI

struct SourceFlowInspector: View {
    @ObservedObject var state: SourceFlowState
    let graph: SourceGraph
    let open: (String) -> Void
    var body: some View {
        VStack(alignment:.leading,spacing:0) {
            VStack(alignment:.leading,spacing:10) {
                HStack {Text(state.selected?.sourceRole ?? "Storage flows").font(.system(size:13,weight:.medium)).foregroundStyle(EbbTheme.tide);Spacer();if state.selected != nil {Button("Clear"){state.select(nil)}}}
                Text(state.selected?.sourceTitle ?? "All connections").font(.system(size:19,weight:.semibold)).lineLimit(2).truncationMode(.middle).textSelection(.enabled).frame(height:44,alignment:.topLeading).frame(maxWidth:.infinity,alignment:.leading).help(state.selected?.sourceTitle ?? "All connections")
                Text(state.selected.map { DiskFormat.bytes($0.bytes) } ?? "\(state.connections.count.formatted()) connections").font(.system(size:25,weight:.medium)).monospacedDigit()
                Text(state.selected == nil ? "The same storage is shown at each step." : "\(state.connections.count.formatted()) direct \(state.connections.count == 1 ? "connection" : "connections")").font(.system(size:13)).foregroundStyle(EbbTheme.secondary)
                HStack {
                    if let path=state.selected?.path,!path.isEmpty {Button("Browse"){open(path)}.help(path)}
                    else {Text("Select a place to browse it.").font(.system(size:13)).foregroundStyle(EbbTheme.secondary)}
                }.frame(height:28)
            }.padding(18)
            Divider().opacity(0.5)
            SourceConnectionsList(rows:state.connections,open:open).frame(maxWidth:.infinity,maxHeight:.infinity)
                .overlay(alignment: .bottom) {
                    LinearGradient(colors: [EbbTheme.panel.opacity(0), EbbTheme.panel], startPoint: .top, endPoint: .bottom)
                        .frame(height: 18).allowsHitTesting(false)
                }
            Divider().opacity(0.5)
            Text("Colors follow owners. Shared data kept outside this scan is excluded.").font(.system(size:13)).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal:false,vertical:true).padding(18)
        }.background(EbbTheme.panel)
    }
}
