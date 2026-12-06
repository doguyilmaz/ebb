import EbbCore
import SwiftUI

extension FindingView {
    func matchesCleanupSafety(_ selection: String) -> Bool {
        selection == "all" || safety == selection || (selection == "user-data" && ["userdata", "system"].contains(safety))
    }
    var cleanupSafetyTitle: String {
        ["regenerable": "App-generated", "caution": "Review first", "user-data": "Personal files", "userdata": "Personal files", "system": "Managed by macOS"][safety] ?? safety
    }
    var keptLocations: Int { min(targets.count, max(0, protection?.keptLocations ?? 0)) }
    var isKept: Bool { keptLocations > 0 && keptLocations == targets.count }
    var reviewBytes: UInt64 { isKept ? 0 : min(bytes, protection?.reviewBytes ?? bytes) }
    var canReview: Bool { !ignored && !isKept && safety != "system" && actions.first != nil && actions.first?.kind != "manual" }
    var partiallyProtectedReviewCount: Int? {
        guard keptLocations > 0, canReview else { return nil }
        return targets.count - keptLocations
    }
    var cleanupActionTitle: String {
        if ignored { return "Ignored" }
        if isKept { return "Kept in place" }
        if !canReview { return "Guidance only" }
        return FindingRemovalPresentation(finding: self).rowTitle
    }
    var safetyColor: Color {
        switch safety {
        case "regenerable": EbbTheme.tide
        case "caution": EbbTheme.warning
        case "user-data", "userdata", "system": EbbTheme.rose
        default: EbbTheme.muted
        }
    }
}
