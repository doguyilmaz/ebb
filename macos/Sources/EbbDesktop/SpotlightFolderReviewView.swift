import EbbRuntime
import SwiftUI

struct SpotlightFolderReviewView: View {
    let folder: SpotlightFolder
    let demo: Bool
    var busy=false
    let run: () -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(alignment:.leading,spacing:18) {
            EbbLabel(text:"Spotlight search")
            Text("Refresh this folder’s search?").font(.system(size:24,weight:.semibold))
            Text("Ask Spotlight to reread this folder’s file metadata. This does not erase the disk’s search index.").font(.system(size:15)).fixedSize(horizontal:false,vertical:true)
            Text(folder.name).font(.system(size:18,weight:.medium)).lineLimit(2).help(folder.url.path)
            WorkspaceScrollView {Text(folder.url.path).font(.system(size:13,design:.monospaced)).textSelection(.enabled).fixedSize(horizontal:false,vertical:true).frame(maxWidth:.infinity,alignment:.leading).padding(10)}
                .frame(height:88).background(EbbTheme.panel,in:RoundedRectangle(cornerRadius:8))
            VStack(alignment:.leading,spacing:12) {
                Label("Your files stay in place.",systemImage:"doc")
                Label("Large folders can take longer. Spotlight may keep working after this request ends.",systemImage:"clock")
            }.font(.system(size:14)).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal:false,vertical:true)
            Group {
                if demo {Label("Demo is preview-only. No Spotlight request will run.",systemImage:"info.circle").font(.system(size:13)).foregroundStyle(EbbTheme.tide)}
                else if busy {Text("Finish the current task before refreshing search.").font(.system(size:13)).foregroundStyle(EbbTheme.orange)}
                else {Text("If files are still missing, check Spotlight’s settings and Search Privacy.").font(.system(size:13)).foregroundStyle(EbbTheme.secondary)}
            }.frame(height:40,alignment:.topLeading)
            HStack {Button("Go back"){dismiss()}.keyboardShortcut(.cancelAction);Spacer();Button("Refresh search"){dismiss();run()}.buttonStyle(EbbButtonStyle(tone:.primary)).keyboardShortcut(.defaultAction).disabled(demo || busy)}
        }.padding(28).frame(width:530).foregroundStyle(EbbTheme.ink).background(EbbTheme.paper).buttonStyle(EbbButtonStyle())
    }
}
