import EbbCore
import SwiftUI

extension FindingView {
    func matchesCleanupSafety(_ selection: String) -> Bool {
        selection == "all" || safety == selection || (selection == "user-data" && ["userdata", "system"].contains(safety))
    }
    var cleanupSafetyTitle: String {
        ["regenerable": "App-generated", "caution": "Review first", "user-data": "Personal files", "userdata": "Personal files", "system": "Managed by macOS"][safety] ?? safety
    }
    var canReview: Bool { !ignored && actions.first != nil && actions.first?.kind != "manual" }
    var safetyColor: Color {
        switch safety {
        case "regenerable": EbbTheme.tide
        case "caution": EbbTheme.warning
        case "user-data", "userdata", "system": EbbTheme.rose
        default: EbbTheme.muted
        }
    }
}
