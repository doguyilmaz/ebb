import EbbCore
import SwiftUI

struct CleanupFindingsSummary: View {
    let findings: [FindingView]

    var body: some View {
        let counts = countFindings()
        let inset = CleanupWorkspaceMetrics.inspectorInset
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Cleanup summary").font(EbbTheme.title).accessibilityAddTraits(.isHeader)
                Text("Open a row to see why it was found.")
                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: CleanupWorkspaceMetrics.inspectorHeadingHeight,
                   maxHeight: CleanupWorkspaceMetrics.inspectorHeadingHeight, alignment: .leading)
            .padding(.horizontal, inset)

            Text("Findings in this view").font(EbbTheme.caption.weight(.semibold)).foregroundStyle(EbbTheme.secondary)
                .frame(height: CleanupWorkspaceMetrics.inspectorNavigationHeight)
                .padding(.horizontal, inset)
                .accessibilityAddTraits(.isHeader)
            WorkspaceDivider()

            WorkspaceScrollView {
                VStack(spacing: 0) {
                    if counts.reviewable > 0 {
                        row("Available to review", detail: "Findings that have a cleanup action.",
                            symbol: "checklist", count: counts.reviewable, tint: EbbTheme.tide)
                    }
                    if counts.guidance > 0 {
                        row("Guidance only", detail: "Read the suggested steps for these findings.",
                            symbol: "info.circle", count: counts.guidance, tint: EbbTheme.secondary)
                    }
                    if counts.ignored > 0 {
                        row("Ignored", detail: "Items you chose to keep out of cleanup.",
                            symbol: "eye.slash", count: counts.ignored, tint: EbbTheme.secondary)
                    }
                }.padding(.horizontal, inset)
            }
            WorkspaceDivider()
            Label("A review lists the affected files and each proposed change.", systemImage: "lock.shield")
                .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                .frame(maxWidth: .infinity, minHeight: CleanupWorkspaceMetrics.footerHeight,
                       maxHeight: CleanupWorkspaceMetrics.footerHeight, alignment: .leading)
                .padding(.horizontal, inset)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(EbbTheme.panel.opacity(0.55))
    }

    private func row(_ title: String, detail: String, symbol: String, count: Int, tint: Color) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                Image(systemName: symbol).font(.system(size: 18, weight: .medium))
                    .foregroundStyle(tint).frame(width: 26).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text(title).font(EbbTheme.heading)
                    Text(detail).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Text(count.formatted()).font(EbbTheme.title).monospacedDigit()
            }.padding(.vertical, 15).accessibilityElement(children: .combine)
            WorkspaceDivider()
        }
    }

    private func countFindings() -> (reviewable: Int, guidance: Int, ignored: Int) {
        var counts = (reviewable: 0, guidance: 0, ignored: 0)
        for finding in findings {
            if finding.ignored { counts.ignored += 1 }
            else if finding.canReview { counts.reviewable += 1 }
            else { counts.guidance += 1 }
        }
        return counts
    }
}
