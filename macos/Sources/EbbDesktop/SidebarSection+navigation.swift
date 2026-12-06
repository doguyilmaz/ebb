extension SidebarSection {
    var navigationTitle: String {
        switch self {
        case .systemActivity: "Activity"
        case .maintenance: "Maintain"
        case .background: "Helpers"
        default: shortTitle
        }
    }
}
