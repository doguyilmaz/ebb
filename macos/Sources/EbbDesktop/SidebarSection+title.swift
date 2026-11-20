extension SidebarSection {
    @MainActor static let ordered = WorkspaceNavigationState.primary + WorkspaceNavigationState.tools + [.settings]

    var title: String { self == .background ? "Background helpers" : rawValue }
}
