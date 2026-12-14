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
        case .trash: "Still uses disk space · Restore from Removed files"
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

struct CleanupSelectionImpact {
    let bytes: UInt64
    let permanent: Int
    let tools: Int
    let trash: Int
    let other: Int

    init(_ selected: [FindingView]) {
        var bytes: UInt64 = 0
        var permanent = 0, tools = 0, trash = 0, other = 0
        for item in selected {
            switch CleanupFindingOutcome(finding: item) {
            case .permanent: permanent += 1
            case .tool: tools += 1
            case .trash: trash += 1
            case .other: other += 1
            case .kept, .guidance, .ignored: continue
            }
            bytes = bytes.addingBytes(item.reviewBytes)
        }
        self.bytes = bytes
        self.permanent = permanent
        self.tools = tools
        self.trash = trash
        self.other = other
    }

    var caption: String {
        var parts: [String] = []
        if permanent > 0 { parts.append("\(permanent.formatted()) permanent") }
        if tools > 0 { parts.append("\(tools.formatted()) by tool") }
        if trash > 0 { parts.append("\(trash.formatted()) to Trash") }
        if other > 0 { parts.append("\(other.formatted()) other") }
        if tools > 0 && parts.count == 1 { parts.append("no undo") }
        return parts.isEmpty ? "Check actions in review" : parts.joined(separator: " · ")
    }

    var detail: String {
        var notes: [String] = []
        if permanent + tools > 0 { notes.append("Ebb can’t undo permanent deletions or tool actions.") }
        if trash > 0 { notes.append("Check Removed files for restore options before you empty the Trash.") }
        if other > 0 || notes.isEmpty { notes.append("Review the action for each item before confirming.") }
        return notes.joined(separator: " ")
    }
}

struct CleanupSizeSlice: Identifiable {
    let kind: CleanupFindingOutcome
    let start: CGFloat
    let end: CGFloat
    var id: CleanupFindingOutcome { kind }

    static func distribution(_ values: [(CleanupFindingOutcome, UInt64)]) -> [Self] {
        let measured = values.filter { $0.0.isReviewable && $0.1 > 0 }
        let total = measured.reduce(CGFloat.zero) { $0 + CGFloat($1.1) }
        var offset: CGFloat = 0
        return measured.map { kind, bytes in
            let start = offset
            offset = min(1, offset + CGFloat(bytes) / total)
            return Self(kind: kind, start: start, end: offset)
        }
    }
}
