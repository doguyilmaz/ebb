import EbbCore
import SwiftUI

extension FindingView {
    func matchesCleanupSafety(_ selection: String) -> Bool {
        selection == "all" || safety == selection || (selection == "user-data" && ["userdata", "system"].contains(safety))
    }
    var cleanupSafetyTitle: String {
        ["regenerable": "App-generated", "caution": "Review first", "user-data": "Personal files", "userdata": "Personal files", "system": "Managed by macOS"][safety] ?? safety
    }
    var canReview: Bool { !ignored && safety != "system" && actions.first != nil && actions.first?.kind != "manual" }
    var cleanupActionTitle: String {
        if ignored { return "Ignored" }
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
