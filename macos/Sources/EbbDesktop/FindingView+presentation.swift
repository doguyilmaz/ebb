import EbbCore
import SwiftUI

extension FindingView {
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
