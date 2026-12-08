import EbbRuntime
import SwiftUI

struct MaintenanceReviewSheet: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var state: MaintenanceState
    let task: MaintenanceTask
    init(store:EbbStore,task:MaintenanceTask){self.store=store;state=store.maintenanceState;self.task=task}
    var body: some View {
        let demo=store.status?.sandboxed != false,busy=store.working || state.isRunning
        switch task {
        case .finderPreviews:
            MaintenanceReviewView(demo:demo,busy:busy){Task{await store.refreshFinderPreviews()}}
        case .spotlightFolder(let folder):
            SpotlightFolderReviewView(folder:folder,demo:demo,busy:busy){
                state.proposedFolder=nil
                Task{await store.refreshSpotlightSearch(folder)}
            }
        }
    }
}
