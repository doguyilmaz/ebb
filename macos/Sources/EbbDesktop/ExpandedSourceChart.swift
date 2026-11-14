import EbbCore
import SwiftUI

struct ExpandedSourceChart: View {
    @ObservedObject var store: EbbStore
    @ObservedObject var state: SourceFlowState
    let graph: SourceGraph
    @State private var details=false
    var body: some View {
        VStack(spacing:12) {
            SourceFlowView(graph:graph,state:state){path in Task{await store.showFolderContents(path)}}.frame(maxWidth:.infinity,maxHeight:.infinity)
            HStack(spacing:14) {
                Text(state.selected.map{ $0.sourceTitle+" · "+DiskFormat.bytes($0.bytes) } ?? "\(DiskFormat.bytes(graph.total)) mapped · Select a group to inspect its connections.").font(.system(size:14)).lineLimit(1).truncationMode(.middle).frame(maxWidth:.infinity,alignment:.leading)
                if let path=state.selected?.path,!path.isEmpty {Button("Open in Explorer"){Task{await store.showFolderContents(path)}}}
                Button("Connections…"){details=true}.popover(isPresented:$details){SourceFlowInspector(state:state,graph:graph){path in Task{await store.showFolderContents(path)}}.frame(width:340,height:520)}
            }.frame(height:36)
        }.padding(12).background(EbbTheme.panel,in:RoundedRectangle(cornerRadius:12))
    }
}
