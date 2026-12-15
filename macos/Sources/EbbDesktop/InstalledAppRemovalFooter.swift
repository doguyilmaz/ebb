import EbbCore
import SwiftUI

struct InstalledAppRemovalFooter: View {
    let app: InstalledApp
    let selected: Set<String>
    let inventory: AppFileInventory
    private var hasReviewableFiles: Bool { !inventory.removablePaths.isEmpty }
    let bytes: UInt64
    let running: Bool
    let working: Bool
    let supportsRemoval: Bool
    let canReconnect: Bool
    let engineVersion: String
    var selectionLink: String? = nil
    var toggleSelection: () -> Void = {}
    var checkingActivity = false
    let review: () -> Void
    let quit: () -> Void
    let reconnect: () -> Void
    @State private var showsConnectionHelp = false

    var body: some View {
        AppRemovalDecisionBar(title: hint, blocked: !hasReviewableFiles || app.apple || !supportsRemoval || checkingActivity || running,
            includesApp: selected.contains(app.path), selectedCount: selected.count, bytes: bytes,
            selectionLink: selectionLink, toggleSelection: toggleSelection,
            reviewEnabled: hasReviewableFiles && !selected.isEmpty && !working && !checkingActivity && !running && !app.apple && supportsRemoval, review: review) {
            if !app.apple, !supportsRemoval {
                Button("Reconnect", action: reconnect).controlSize(.large).disabled(!canReconnect)
            } else if !app.apple, hasReviewableFiles, running {
                Button("Quit app", action: quit).controlSize(.large).help("Ask \(app.name) to quit normally")
            }
        } evidence: {
            if !app.apple, !supportsRemoval {
                Button("Connection details") { showsConnectionHelp = true }.buttonStyle(.borderless)
                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.tide).accessibilityLabel("Why app removal is unavailable")
                    .popover(isPresented: $showsConnectionHelp) { AppRemovalConnectionHelp(version: engineVersion) }
            } else if !app.apple, supportsRemoval, !selected.isEmpty {
                HStack(spacing: 12) {
                    AppUncheckedCount(inventory: inventory, selection: selected)
                    if inventory.protectedCount > 0 {
                        Label("\(inventory.protectedCount.formatted()) protected", systemImage: "lock")
                    }
                }.font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
            }
        }
    }

    private var hint: String {
        if app.apple { return "Apple apps and their data stay on your Mac." }
        if !supportsRemoval { return "App removal needs a newer ebb" }
        if !hasReviewableFiles { return "This app and its files stay on your Mac" }
        if checkingActivity { return "Checking which apps are running…" }
        if running { return "Quit this app before reviewing removal" }
        if selected.isEmpty { return "Select files to review" }
        if !selected.contains(app.path) { return "Keep app · selected data to Trash" }
        return selected.count == 1 ? "App to Trash · keep related files" : "Move app and selected data to Trash"
    }
}
