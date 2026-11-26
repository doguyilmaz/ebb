import EbbCore
import SwiftUI

struct CleanupFindingsSummary: View {
    let findings: [FindingView]
    var showsSelection = false
    var sourceUnavailable = false

    var body: some View {
        let counts = Counts(findings)
        let inset = CleanupWorkspaceMetrics.inspectorInset
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text(showsSelection ? "Review selection" : "Cleanup summary").font(EbbTheme.title).accessibilityAddTraits(.isHeader)
                Text("Open a row to see why it was found and what would change.")
                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: CleanupWorkspaceMetrics.inspectorHeadingHeight,
                   maxHeight: CleanupWorkspaceMetrics.inspectorHeadingHeight, alignment: .leading)
            .padding(.horizontal, inset)

            Text(showsSelection ? "Proposed actions" : "Review status").font(EbbTheme.caption.weight(.semibold)).foregroundStyle(EbbTheme.secondary)
                .frame(height: CleanupWorkspaceMetrics.inspectorNavigationHeight)
                .padding(.horizontal, inset)
                .accessibilityAddTraits(.isHeader)
            WorkspaceDivider()

            WorkspaceScrollView {
                HStack(spacing: 28) {
                    ring(counts)
                    VStack(spacing: 0) {
                        row(showsSelection ? "Checked for review" : sourceUnavailable ? "Saved suggestions" : "Available to review", detail: counts.actions,
                            count: counts.reviewable, tint: showsSelection && counts.permanent > 0 ? EbbTheme.warning : EbbTheme.tide)
                        if !showsSelection {
                            if counts.kept > 0 {
                                WorkspaceDivider()
                                row("Kept in place", detail: "Protected locations stay on disk.", count: counts.kept, tint: EbbTheme.secondary)
                            }
                            WorkspaceDivider()
                            row("Guidance only", detail: "Open a finding for its suggested steps.",
                                count: counts.guidance, tint: EbbTheme.palette[0])
                            if counts.ignored > 0 {
                                WorkspaceDivider()
                                row("Ignored", detail: "Kept out of cleanup.", count: counts.ignored, tint: EbbTheme.muted)
                            }
                        }
                    }
                }.padding(.horizontal, inset).padding(.vertical, 22)
            }
            WorkspaceDivider()
            Label(sourceUnavailable ? "Choose a location and scan again to review these suggestions." :
                  "A review lists the affected files and each proposed change.", systemImage: "lock.shield")
                .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                .frame(maxWidth: .infinity, minHeight: CleanupWorkspaceMetrics.footerHeight,
                       maxHeight: CleanupWorkspaceMetrics.footerHeight, alignment: .leading)
                .padding(.horizontal, inset)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func ring(_ counts: Counts) -> some View {
        let total = Double(max(1, findings.count))
        let review = Double(counts.reviewable) / total
        let guidance = Double(counts.reviewable + counts.guidance) / total
        let kept = Double(counts.reviewable + counts.guidance + counts.kept) / total
        let unit = showsSelection ? (findings.count == 1 ? "item" : "items") : (findings.count == 1 ? "finding" : "findings")
        return ZStack {
            Circle().strokeBorder(EbbTheme.line.opacity(0.55), lineWidth: 12)
            segment(from: 0, to: review, color: EbbTheme.tide)
            segment(from: review, to: guidance, color: EbbTheme.palette[0])
            segment(from: guidance, to: kept, color: EbbTheme.secondary)
            segment(from: kept, to: 1, color: EbbTheme.muted)
            VStack(spacing: 2) {
                Text(findings.count.formatted()).font(EbbTheme.display).monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
                Text(unit).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
            }.padding(20)
        }.frame(width: 144, height: 144)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(findings.count.formatted()) \(unit) shown")
    }

    @ViewBuilder private func segment(from start: Double, to end: Double, color: Color) -> some View {
        if end > start {
            Circle().trim(from: start, to: end)
                .stroke(color, lineWidth: 12).rotationEffect(.degrees(-90)).padding(6)
        }
    }

    private func row(_ title: String, detail: String, count: Int, tint: Color) -> some View {
        HStack(spacing: 12) {
            Circle().fill(tint).frame(width: 8, height: 8).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(EbbTheme.heading)
                Text(detail).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }.frame(maxWidth: .infinity, alignment: .leading)
            Text(count.formatted()).font(EbbTheme.title).monospacedDigit()
        }.padding(.vertical, 14).accessibilityElement(children: .combine)
    }

    private struct Counts {
        var trash = 0
        var permanent = 0
        var tools = 0
        var other = 0
        var guidance = 0
        var kept = 0
        var keptWithinReview = 0
        var ignored = 0
        var reviewable: Int { trash + permanent + tools + other }

        var actions: String {
            var text: [String] = []
            if trash > 0 { text.append("\(trash.formatted()) to Trash") }
            if permanent > 0 { text.append("\(permanent.formatted()) permanent \(permanent == 1 ? "deletion" : "deletions")") }
            if tools > 0 { text.append("\(tools.formatted()) with an app tool") }
            if other > 0 { text.append("\(other.formatted()) explained in review") }
            if keptWithinReview > 0 { text.append("\(keptWithinReview.formatted()) \(keptWithinReview == 1 ? "location kept" : "locations kept")") }
            return text.isEmpty ? "No cleanup actions in this view." : text.joined(separator: " · ")
        }

        init(_ findings: [FindingView]) {
            for finding in findings {
                if finding.ignored { ignored += 1 }
                else if finding.isKept { kept += 1 }
                else if !finding.canReview { guidance += 1 }
                else {
                    keptWithinReview += finding.keptLocations
                    switch FindingRemovalPresentation(finding: finding) {
                    case .trash: trash += 1
                    case .permanentDeletion: permanent += 1
                    case .tool: tools += 1
                    default: other += 1
                    }
                }
            }
        }
    }
}
