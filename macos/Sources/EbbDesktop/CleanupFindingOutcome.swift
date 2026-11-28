import EbbCore
import SwiftUI

enum CleanupFindingOutcome: String, CaseIterable {
    case permanent, tool, other, trash, kept, guidance, ignored

    init(finding: FindingView) {
        if finding.ignored { self = .ignored }
        else if finding.isKept { self = .kept }
        else if !finding.canReview { self = .guidance }
        else {
            self = switch FindingRemovalPresentation(finding: finding) {
            case .trash: .trash
            case .permanentDeletion: .permanent
            case .tool: .tool
            default: .other
            }
        }
    }

    var title: String {
        switch self {
        case .permanent: "Delete permanently"
        case .trash: "Move to Trash"
        case .tool: "Use an app cleanup tool"
        case .other: "Action explained in review"
        case .kept: "Kept in place"
        case .guidance: "Guidance only"
        case .ignored: "Ignored"
        }
    }

    var isReviewable: Bool {
        switch self {
        case .permanent, .trash, .tool, .other: true
        case .kept, .guidance, .ignored: false
        }
    }

    var detail: String {
        switch self {
        case .permanent: "Cannot be undone"
        case .trash: "Still uses disk space in Trash"
        case .tool: "Ebb cannot undo tool changes"
        case .other: "Check the effect before confirming"
        case .kept: "Protected locations"
        case .guidance: "Handle in the owning app or macOS"
        case .ignored: "Excluded from review"
        }
    }

    var symbol: String {
        switch self {
        case .permanent: "trash.slash"
        case .trash: "trash"
        case .tool: "wrench.adjustable"
        case .other: "doc.text.magnifyingglass"
        case .kept: "lock.shield"
        case .guidance: "info.circle"
        case .ignored: "eye.slash"
        }
    }

    var tint: Color {
        switch self {
        case .permanent: EbbTheme.warning
        case .trash: EbbTheme.tide
        case .tool: EbbTheme.palette[2]
        case .other: EbbTheme.palette[5]
        case .kept: EbbTheme.secondary
        case .guidance: EbbTheme.palette[0]
        case .ignored: EbbTheme.muted
        }
    }
}
