import EbbCore
import SwiftUI

struct AppInspectionDetailSurface<Files: View>: View {
    let keptReport: ApplicationInspectionReport?
    var evidencePage: AppInspectionEvidencePage? = nil
    let isCurrent: Bool
    let onClose: () -> Void
    @ViewBuilder let files: () -> Files

    var body: some View {
        let isShowingKept = keptReport != nil
        files()
            .accessibilityElement(children: .contain)
            .opacity(isShowingKept ? 0 : 1)
            .allowsHitTesting(!isShowingKept)
            .disabled(isShowingKept)
            .accessibilityHidden(isShowingKept)
            .overlay {
                if let keptReport {
                    AppInspectionKeptFiles(report: keptReport, isCurrent: isCurrent, initialPage: evidencePage, onClose: onClose)
                        .transition(.opacity)
                }
            }
    }
}
