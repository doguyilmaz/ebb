import EbbCore
import SwiftUI

struct CleanupFindingsSummary: View {
    let findings: [FindingView]
    var showsSelection = false
    var sourceUnavailable = false

    var body: some View {
        let counts = Counts(findings)
        let outcomes = counts.outcomes
        let inset = CleanupWorkspaceMetrics.inspectorInset
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text(showsSelection ? "Review selection" : "Cleanup summary").font(EbbTheme.title).accessibilityAddTraits(.isHeader)
                Text(showsSelection ? "Open a checked item to see its files and why ebb found them." :
                     "Open an item to see its files and why ebb found them.")
                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: CleanupWorkspaceMetrics.inspectorHeadingHeight,
                   maxHeight: CleanupWorkspaceMetrics.inspectorHeadingHeight, alignment: .leading)
            .padding(.horizontal, inset)

            Text("Proposed actions").font(EbbTheme.caption.weight(.semibold)).foregroundStyle(EbbTheme.secondary)
                .frame(height: CleanupWorkspaceMetrics.inspectorNavigationHeight)
                .padding(.horizontal, inset)
                .accessibilityAddTraits(.isHeader)
            WorkspaceDivider()

            WorkspaceScrollView {
                HStack(alignment: .top, spacing: 28) {
                    ring(outcomes).padding(.top, 5)
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Text(showsSelection ? "Checked for review" : sourceUnavailable ? "Saved suggestions" : "Available to review")
                                .font(EbbTheme.heading)
                            Spacer(minLength: 8)
                            Text(counts.reviewable.formatted()).font(EbbTheme.heading).monospacedDigit()
                        }
                        .padding(.bottom, 9).accessibilityElement(children: .combine)
                        ForEach(outcomes) { outcome in
                            WorkspaceDivider()
                            row(outcome)
                        }
                        if counts.keptWithinReview > 0 {
                            Text("Protected locations within these reviewable items stay in place (\(counts.keptWithinReview.formatted())).")
                                .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                                .fixedSize(horizontal: false, vertical: true).padding(.top, 12)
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

    private func ring(_ outcomes: [Outcome]) -> some View {
        let unit = showsSelection ? (findings.count == 1 ? "item" : "items") : (findings.count == 1 ? "finding" : "findings")
        return ZStack {
            Circle().strokeBorder(EbbTheme.line.opacity(0.55), lineWidth: 12)
            ForEach(outcomes) { outcome in
                Circle().trim(from: outcome.start, to: outcome.end)
                    .stroke(outcome.kind.tint, lineWidth: 12).rotationEffect(.degrees(-90)).padding(6)
            }
            VStack(spacing: 2) {
                Text(findings.count.formatted()).font(EbbTheme.display).monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
                Text(unit).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
            }.padding(20)
        }.frame(width: 144, height: 144)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(findings.count.formatted()) \(unit) shown")
    }

    private func row(_ outcome: Outcome) -> some View {
        HStack(spacing: 12) {
            Image(systemName: outcome.kind.symbol).font(.system(size: 13, weight: .medium))
                .foregroundStyle(outcome.kind.tint).frame(width: 20).accessibilityHidden(true)
            Text(outcome.kind.title).font(EbbTheme.body.weight(.medium))
                .foregroundStyle(outcome.kind == .permanent ? EbbTheme.warning : EbbTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Text(outcome.count.formatted()).font(EbbTheme.heading).monospacedDigit()
        }
        .frame(minHeight: 40)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(outcome.kind.title)
        .accessibilityValue(outcome.count.formatted())
        .accessibilityIdentifier("cleanup.summary.\(outcome.kind.rawValue)")
    }

    private struct Outcome: Identifiable {
        enum Kind: String, CaseIterable {
            case permanent, trash, tool, other, kept, guidance, ignored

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

        let kind: Kind
        let count: Int
        let start: Double
        let end: Double
        var id: Kind { kind }
    }

    private struct Counts {
        var values: [Outcome.Kind: Int] = [:]
        var keptWithinReview = 0
        var reviewable: Int { values[.trash, default: 0] + values[.permanent, default: 0] + values[.tool, default: 0] + values[.other, default: 0] }

        var outcomes: [Outcome] {
            let total = Double(max(1, values.values.reduce(0, +)))
            var consumed = 0
            return Outcome.Kind.allCases.compactMap { kind in
                guard let count = values[kind] else { return nil }
                let start = Double(consumed) / total
                consumed += count
                return Outcome(kind: kind, count: count, start: start, end: Double(consumed) / total)
            }
        }

        init(_ findings: [FindingView]) {
            for finding in findings {
                let kind: Outcome.Kind
                if finding.ignored { kind = .ignored }
                else if finding.isKept { kind = .kept }
                else if !finding.canReview { kind = .guidance }
                else {
                    keptWithinReview += finding.keptLocations
                    kind = switch FindingRemovalPresentation(finding: finding) {
                    case .trash: .trash
                    case .permanentDeletion: .permanent
                    case .tool: .tool
                    default: .other
                    }
                }
                values[kind, default: 0] += 1
            }
        }
    }
}
