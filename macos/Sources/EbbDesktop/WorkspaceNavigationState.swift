import SwiftUI

@MainActor
final class WorkspaceNavigationState: ObservableObject {
    static let primary: [SidebarSection] = [.overview, .explore, .findings, .apps, .duplicates]
    static let tools: [SidebarSection] = [.sources, .homebrew, .history, .activity, .systemActivity, .maintenance, .background]
    @Published private(set) var showsTools = false
    private(set) var returnSection: SidebarSection = .overview

    func showTools(from selection: SidebarSection) {
        if Self.primary.contains(selection) { returnSection = selection }
        showsTools = true
    }
    func selectionChanged(_ selection: SidebarSection) {
        if Self.tools.contains(selection) { showsTools = true }
        else if Self.primary.contains(selection) { returnSection = selection; showsTools = false }
    }
    func returnToMain() -> SidebarSection { showsTools = false; return returnSection }
}
