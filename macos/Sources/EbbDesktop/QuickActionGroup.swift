enum QuickActionGroup: String, CaseIterable, Identifiable {
    case space = "Make room", apps = "Manage apps", care = "Care for your Mac"
    var id: Self { self }
    var actions: [WorkspaceQuickAction] {
        switch self {
        case .space: [.cleanup, .largeFiles, .duplicates]
        case .apps: [.apps, .leftovers, .background]
        case .care: [.systemActivity, .maintenance, .developer]
        }
    }
}
