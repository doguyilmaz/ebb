enum QuickActionGroup: String, CaseIterable, Identifiable {
    case space = "Make room", apps = "Manage apps", care = "Care for your Mac"
    var id: Self { self }
    var symbol: String {
        switch self {
        case .space: "internaldrive"
        case .apps: "square.grid.2x2"
        case .care: "waveform.path.ecg"
        }
    }
    var guidance: String {
        switch self {
        case .space: "Find what takes up space, then decide what to keep."
        case .apps: "Review installed apps, their leftovers and background helpers."
        case .care: "Understand activity, repair previews or review developer files."
        }
    }
    var actions: [WorkspaceQuickAction] {
        switch self {
        case .space: [.cleanup, .largeFiles, .duplicates]
        case .apps: [.apps, .leftovers, .background]
        case .care: [.systemActivity, .maintenance, .developer]
        }
    }
}
