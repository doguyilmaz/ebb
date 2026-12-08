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
                if inventory.files(matching: filter, selection: selection).roots.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: filter.scope == .kept ? "lock" : "doc.text.magnifyingglass")
                            .font(.system(size: 24)).foregroundStyle(EbbTheme.muted)
                        Text(emptyState.title)
                            .font(.system(size: 15, weight: .medium))
                        Text(emptyState.hint)
                            .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                    }.padding(20).allowsHitTesting(false)
                }
            }
    }

    private var emptyState: (title: String, hint: String) {
        if !filter.term.isEmpty { return ("No matching files", "Try a different name or location.") }
        switch filter.scope {
        case .selected: return ("No files selected", "Choose files in All files to review them here.")
        case .kept: return ("No protected files in this result", "Files that ebb excludes from removal appear here.")
        case .all: return ("No files found", "Check the app again to look for related files.")
        }
    }
}
