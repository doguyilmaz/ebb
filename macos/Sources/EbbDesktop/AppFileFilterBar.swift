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
                    if !inventory.applicationPaths.isEmpty {
                        Button("App only") { selection = inventory.applicationPaths }
                        if !inventory.resetPaths.isEmpty {
                            Button("App and data") { selection = inventory.ordinarySelection }
                        }
                    }
                    if !inventory.resetPaths.isEmpty {
                        Button("App data only") { selection = inventory.resetPaths }
                    }
                    if !inventory.cachePaths.isEmpty {
                        Button("Caches only") { selection = inventory.cachePaths }
                    }
                    if !inventory.personalHistoryPaths.isEmpty {
                        Button("Recent document history only") { selection = inventory.personalHistoryPaths }
                    }
                    Divider()
                    Button("Deselect all") { selection = [] }.disabled(selection.isEmpty)
                }
            }.fixedSize().disabled(!canSelect || inventory?.removablePaths.isEmpty != false)
                .help("Replace the selection across all file views. Choose helpers and browser connections in the list.")
        }.padding(.horizontal, AppWorkspaceMetrics.inset)
            .frame(height: AppWorkspaceMetrics.fileControlsHeight)
    }
}
