import SwiftUI

extension SidebarSection {
    var accent: Color {
        switch self {
        case .overview, .sources, .systemActivity: EbbTheme.tide
        case .explore, .apps, .homebrew: EbbTheme.blue
        case .findings: EbbTheme.warning
        case .duplicates: EbbTheme.violet
        case .history: EbbTheme.rose
        case .activity, .settings, .background, .maintenance: EbbTheme.muted
        }
    }
    var shortTitle: String {
        switch self {
        case .overview: "Storage"
        case .explore: "Browse"
        case .findings: "Clean up"
        case .activity: "Removed"
        default: rawValue
        }
    }
}
