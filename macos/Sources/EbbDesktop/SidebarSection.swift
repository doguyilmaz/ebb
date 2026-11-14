enum SidebarSection: String, CaseIterable, Identifiable {
    case overview = "Storage"
    case explore = "Browse"
    case findings = "Clean up"
    case apps = "Apps"
    case duplicates = "Duplicates"
    case sources = "Insights"
    case history = "History"
    case activity = "Removed files"
    case settings = "Settings"
    case background = "Background items"
    case maintenance = "Maintenance"
    case systemActivity = "System activity"
    case homebrew = "Homebrew"

    var id: Self { self }

    var symbol: String {
        switch self {
        case .overview: "circle.lefthalf.filled"
        case .explore: "chart.pie"
        case .findings: "sparkles"
        case .apps: "square.grid.2x2"
        case .duplicates: "doc.on.doc"
        case .sources: "chart.xyaxis.line"
        case .history: "clock.arrow.circlepath"
        case .activity: "arrow.uturn.backward"
        case .settings: "gearshape"
        case .background: "app.connected.to.app.below.fill"
        case .maintenance: "wrench.adjustable"
        case .systemActivity: "waveform.path.ecg"
        case .homebrew: "shippingbox"
        }
    }
}
