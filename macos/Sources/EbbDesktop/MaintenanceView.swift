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
                VStack(alignment: .leading, spacing: 20) {
                    HStack(alignment: .top, spacing: 0) {
                        MaintenanceTaskCard(kind: .finderPreviews, phase: state.phase,
                            scope: "Generated preview data", actionTitle: "Review refresh…",
                            disabled: store.working || state.preparingFolder || state.choosingFolder,
                            action: { reviewing = true }, stop: state.requestStop)
                        Rectangle().fill(EbbTheme.line).frame(width: 1).padding(.vertical, 22)
                        MaintenanceTaskCard(kind: .spotlightSearch, phase: spotlightPhase,
                            preparing: state.preparingFolder,
                            failureTitle: state.folderReviewError == nil ? "The request couldn’t be completed." : "Choose an accessible folder.",
                            scope: state.lastSpotlightFolder.map { "Folder: " + $0.name } ?? "A folder you choose",
                            scopeHelp: state.lastSpotlightFolder?.url.path ?? "",
                            actionTitle: state.choosingFolder ? "Choosing…" : state.preparingFolder ? "Reading folder…" : "Choose folder…",
                            disabled: store.working || state.preparingFolder || state.choosingFolder,
                            action: { Task { await store.chooseSpotlightFolder() } },
                            stop: { if state.preparingFolder { state.cancelFolderReview() } else { state.requestStop() } })
                    }.fixedSize(horizontal: false, vertical: true)
                        .background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(EbbTheme.line, lineWidth: 1))
                    HStack(spacing: 8) {
                        Image(systemName: "info.circle").accessibilityHidden(true)
                        Text("Excluded locations or a full Spotlight reindex?")
                        Link("Apple’s guide ↗", destination: URL(string: "https://support.apple.com/en-us/102321")!)
                            .buttonStyle(.plain)
                            .foregroundStyle(EbbTheme.tide)
                    }.font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).padding(.horizontal, 4)
                    Divider()
                    HStack(spacing: 16) {
                        Image(systemName: "point.3.connected.trianglepath.dotted")
                            .font(.system(size: 22)).foregroundStyle(EbbTheme.tide).frame(width: 44)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Apps starting in the background?").font(.system(size: 16, weight: .medium))
                            Text("Review their helpers and where they come from.").font(.system(size: 14)).foregroundStyle(EbbTheme.secondary)
                        }
                        Spacer(minLength: 12)
                        Button("Background helpers") { store.section = .background }
                    }.padding(.vertical, 4)
                }.frame(maxWidth: 1040, alignment: .leading).padding(.horizontal, 24).padding(.bottom, 24)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }.sheet(isPresented:$reviewing){MaintenanceReviewSheet(store:store,task:.finderPreviews)}
            .sheet(item:$state.proposedFolder){folder in MaintenanceReviewSheet(store:store,task:.spotlightFolder(folder))}
    }
    private var spotlightPhase: MaintenancePhase {
        if let error=state.folderReviewError{return .failed(error)}
        return state.phase(for:.spotlightSearch)
    }
}
