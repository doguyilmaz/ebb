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
        case .space: "See what’s using space and choose what to keep."
        case .apps: "Review installed apps and files from earlier installations."
        case .care: "Check Mac activity, previews and developer files."
        }
    }
    var actions: [WorkspaceQuickAction] {
        switch self {
        case .space: [.cleanup, .largeFiles, .duplicates]
        case .apps: [.apps, .leftovers, .background]
        case .care: [.systemActivity, .maintenance, .developer]
        }
    }
    @MainActor var relatedCommands: [PaletteCommand] {
        switch self {
        case .space: [PaletteCatalog.similarImages, PaletteCatalog.similarPDFs]
        case .apps: [PaletteCatalog.appLeftBehind, PaletteCatalog.appUpdates]
        case .care: [PaletteCatalog.brewUpdates, PaletteCatalog.settings]
        }
    }
}
