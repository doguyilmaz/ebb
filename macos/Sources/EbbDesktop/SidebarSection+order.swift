extension SidebarSection {
    @MainActor static let ordered = WorkspaceNavigationState.primary + WorkspaceNavigationState.tools + [.settings]
}
