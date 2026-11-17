import SwiftUI

struct AppFileFilterBar: View {
    @Binding var filter: AppFileFilter
    @Binding var selection: Set<String>
    let inventory: AppFileInventory?
    let canSelect: Bool

    var body: some View {
        HStack(spacing: 12) {
            EbbSearchField(prompt: "Find a file or location", text: $filter.query)
                .frame(minWidth: 160, maxWidth: .infinity)
            Picker("Show app files", selection: $filter.scope) {
                ForEach(AppFileScope.allCases) { Text($0.rawValue).tag($0) }
            }.labelsHidden().pickerStyle(.segmented).frame(width: 208)
            Menu("Select…") {
                if let inventory {
                    Button(inventory.personalHistoryPaths.isEmpty ? "App and related files" : "App and related files — keep history") { selection = inventory.ordinarySelection }
                    Button(inventory.personalHistoryPaths.isEmpty ? "App data only — keep the app" : "App data — keep app and history") { selection = inventory.dataPaths }
                    Button("Caches only") { selection = inventory.cachePaths }
                    if !inventory.personalHistoryPaths.isEmpty {
                        Button("Recent document history only") { selection = inventory.personalHistoryPaths }
                    }
                    Divider()
                    Button("Deselect all") { selection = [] }
                }
            }.fixedSize().disabled(!canSelect || inventory?.removablePaths.isEmpty != false)
                .help("Selection shortcuts apply across all file views")
        }.padding(.horizontal, AppWorkspaceMetrics.inset)
            .frame(height: AppWorkspaceMetrics.fileControlsHeight)
    }
}
