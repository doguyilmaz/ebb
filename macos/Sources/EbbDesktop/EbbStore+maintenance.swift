import AppKit
import EbbRuntime
import Foundation

extension EbbStore {
    func refreshFinderPreviews() async {await runMaintenance(.finderPreviews)}
    func refreshSpotlightSearch(_ folder: SpotlightFolder) async {await runMaintenance(.spotlightFolder(folder))}
    private func runMaintenance(_ task: MaintenanceTask) async {
        guard !working,status?.sandboxed==false else{return}
        let id=UUID(),message=task.kind == .finderPreviews ? "Refreshing Finder previews…":"Refreshing folder search…"
        maintenanceRequest=id;busyAction=message
        defer {
            if maintenanceRequest==id {maintenanceRequest=nil;if busyAction==message {busyAction=nil}}
        }
        await maintenanceState.run(task)
    }
    func chooseSpotlightFolder() async {
        guard section == .maintenance,!working,!maintenanceState.choosingFolder,!maintenanceState.preparingFolder else{return}
        let state=maintenanceState,panel=NSOpenPanel();state.choosingFolder=true;state.folderPicker=panel
        defer {state.choosingFolder=false;state.folderPicker=nil}
        panel.canChooseDirectories=true;panel.canChooseFiles=false;panel.canCreateDirectories=false
        panel.treatsFilePackagesAsDirectories=false;panel.resolvesAliases=true;panel.allowsMultipleSelection=false
        panel.prompt="Choose folder";panel.message="Choose the folder where search results are missing. You can review the request before running it."
        guard await panel.begin() == .OK,let url=panel.url,section == .maintenance,!working else{return}
        // The picker has finished; canceling an older preparation must not
        // try to cancel this already-completed panel.
        state.folderPicker=nil;state.choosingFolder=false
        await state.prepareFolder(url)
    }
}
