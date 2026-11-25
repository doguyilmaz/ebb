import SwiftUI

struct AppFilesFilteredView: View {
    let inventory: AppFileInventory
    @Binding var selection: Set<String>
    let filter: AppFileFilter
    let reveal: (String) -> Void
    var selectionEnabled = true
    var covered = false
    var inspect: (AppFileEvidenceRoute) -> Void = { _ in }

    var body: some View {
        AppFilesOutline(inventory: inventory, selection: $selection, reveal: reveal, selectionEnabled: selectionEnabled,
                        filter: filter, covered: covered, inspect: inspect)
            .overlay {
                if filter.visiblePaths(in: inventory, selection: selection).isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: filter.scope == .kept ? "lock" : "doc.text.magnifyingglass")
                            .font(.system(size: 24)).foregroundStyle(EbbTheme.muted)
                        Text(filter.query.isEmpty && filter.scope == .selected ? "No files selected" : filter.query.isEmpty && filter.scope == .kept ? "No kept files in this result" : "No matching files")
                            .font(.system(size: 15, weight: .medium))
                        Text("Change the view or search to see other files.")
                            .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                    }.padding(20).allowsHitTesting(false)
                }
            }
    }
}
