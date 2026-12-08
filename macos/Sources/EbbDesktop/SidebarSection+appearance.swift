import SwiftUI

extension SidebarSection {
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
