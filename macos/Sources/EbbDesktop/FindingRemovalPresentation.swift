import EbbCore

/// A scan-time explanation, never an execution plan. Review resolves current
/// availability, protection and command fallbacks before any change is offered.
struct FindingRemovalPresentation {
    let title: String
    let symbol: String
    let permanent: Bool

    init(finding: FindingView) {
        let kind = finding.actions.first.map { action in
            action.kind == "manual" || finding.safety == "system" ? "manual" :
                ["user-data", "userdata"].contains(finding.safety) ? "trash" : action.kind
        }
        switch kind {
        case "trash": (title, symbol, permanent) = ("Move to Trash", "trash", false)
        case "delete", "empty-trash": (title, symbol, permanent) = ("Delete permanently", "trash.slash", true)
        case "command": (title, symbol, permanent) = ("Use the app’s cleanup tool", "wrench.adjustable", false)
        case "manual": (title, symbol, permanent) = ("Handle in the owning app", "info.circle", false)
        case nil: (title, symbol, permanent) = ("After removal", "info.circle", false)
        default: (title, symbol, permanent) = ("Check the removal review", "doc.text.magnifyingglass", false)
        }
    }
}
