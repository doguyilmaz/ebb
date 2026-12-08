import EbbCore

/// A scan-time explanation, never an execution plan. Review resolves current
/// availability, protection and command fallbacks before any change is offered.
enum FindingRemovalPresentation {
    case trash, permanentDeletion, tool, manual, unspecified, unrecognized

    init(finding: FindingView) {
        let kind = finding.actions.first.map { action in
            action.kind == "manual" || finding.safety == "system" ? "manual" :
                ["user-data", "userdata"].contains(finding.safety) ? "trash" : action.kind
        }
        switch kind {
        case "trash": self = .trash
        case "delete", "empty-trash": self = .permanentDeletion
        case "command": self = .tool
        case "manual": self = .manual
        case nil: self = .unspecified
        default: self = .unrecognized
        }
    }

    var permanent: Bool { self == .permanentDeletion }

    var title: String {
        switch self {
        case .trash: "Move to Trash"
        case .permanentDeletion: "Delete permanently"
        case .tool: "Use the app’s cleanup tool"
        case .manual: "Handle in the owning app"
        case .unspecified: "After removal"
        case .unrecognized: "Check the removal review"
        }
    }

    var symbol: String {
        switch self {
        case .trash: "trash"
        case .permanentDeletion: "trash.slash"
        case .tool: "wrench.adjustable"
        case .manual, .unspecified: "info.circle"
        case .unrecognized: "doc.text.magnifyingglass"
        }
    }

    var rowTitle: String {
        switch self {
        case .trash: "Trash"
        case .permanentDeletion: "Delete permanently"
        case .tool: "App tool"
        case .manual, .unspecified: "Guidance only"
        case .unrecognized: "See action in review"
        }
    }
}
