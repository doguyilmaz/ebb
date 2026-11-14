import EbbRuntime
import SwiftUI

struct MaintenanceView: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: MaintenanceState
    @State private var reviewing=false
    init(store:EbbStore){self.store=store;state=store.maintenanceState}
    var body: some View {
        VStack(spacing:0) {
            EbbPageHeading(title:"Maintenance",subtitle:"Refresh Finder previews or ask Spotlight to reread a folder.").frame(maxWidth:.infinity,alignment:.leading).padding(24)
            WorkspaceScrollView {
                VStack(alignment:.leading,spacing:0) {
                    HStack(alignment:.top,spacing:18) {
                        Image(systemName:"photo.on.rectangle.angled").font(.system(size:25,weight:.medium)).foregroundStyle(EbbTheme.blue).frame(width:42,height:42).accessibilityHidden(true)
                        VStack(alignment:.leading,spacing:10) {
                            Text("Finder previews").font(.system(size:20,weight:.semibold))
                            Text("Missing thumbnails or Quick Look previews? Refresh their generated data.").font(.system(size:15)).foregroundStyle(EbbTheme.secondary)
                            MaintenanceTaskStatus(phase:state.phase,kind:.finderPreviews,stop:state.requestStop)
                        }.frame(maxWidth:.infinity,alignment:.leading)
                        Button("Review refresh…"){reviewing=true}.disabled(store.working || state.preparingFolder || state.choosingFolder).fixedSize().frame(width:160).padding(.top,5)
                    }.padding(.vertical,22)
                    Divider()
                    HStack(alignment:.top,spacing:18) {
                        Image(systemName:"magnifyingglass").font(.system(size:25,weight:.medium)).foregroundStyle(EbbTheme.violet).frame(width:42,height:42).accessibilityHidden(true)
                        VStack(alignment:.leading,spacing:10) {
                            Text("Spotlight search").font(.system(size:20,weight:.semibold))
                            Text("Refresh the folder whose files are missing or out of date in search.").font(.system(size:15)).foregroundStyle(EbbTheme.secondary)
                            Text(state.lastSpotlightFolder.map{"Folder: "+$0.name} ?? "Choose a folder, then review the request.").font(.system(size:14)).foregroundStyle(EbbTheme.secondary).lineLimit(1).truncationMode(.middle).frame(height:22,alignment:.leading).help(state.lastSpotlightFolder?.url.path ?? "")
                            MaintenanceTaskStatus(phase:spotlightPhase,kind:.spotlightSearch,preparing:state.preparingFolder,failureTitle:state.folderReviewError == nil ? "The request couldn’t be completed.":"Choose an accessible folder.",stop:{if state.preparingFolder{state.cancelFolderReview()}else{state.requestStop()}})
                            HStack {
                                Text("For excluded locations or a full reindex:").font(.system(size:13)).foregroundStyle(EbbTheme.secondary)
                                Link("Apple’s guide ↗",destination:URL(string:"https://support.apple.com/en-us/102321")!).font(.system(size:13,weight:.medium))
                            }
                        }.frame(maxWidth:.infinity,alignment:.leading)
                        Button(state.choosingFolder ? "Choosing…":state.preparingFolder ? "Reading folder…":"Choose folder…"){Task{await store.chooseSpotlightFolder()}}.disabled(store.working || state.preparingFolder || state.choosingFolder).fixedSize().frame(width:160).padding(.top,5)
                    }.padding(.vertical,24)
                    Divider()
                    HStack(spacing:16) {
                        VStack(alignment:.leading,spacing:8) {
                            Text("Apps starting in the background?").font(.system(size:16,weight:.medium))
                            Text("Review their helpers and where they come from.").font(.system(size:14)).foregroundStyle(EbbTheme.secondary)
                        };Spacer(minLength:12);Button("Background items"){store.section = .background}
                    }.padding(.vertical,26)
                }.frame(maxWidth:980,alignment:.leading).padding(.horizontal,28).frame(maxWidth:.infinity,alignment:.leading)
            }
        }.sheet(isPresented:$reviewing){MaintenanceReviewSheet(store:store,task:.finderPreviews)}
            .sheet(item:$state.proposedFolder){folder in MaintenanceReviewSheet(store:store,task:.spotlightFolder(folder))}
    }
    private var spotlightPhase: MaintenancePhase {
        if let error=state.folderReviewError{return .failed(error)}
        return state.phase(for:.spotlightSearch)
    }
}
