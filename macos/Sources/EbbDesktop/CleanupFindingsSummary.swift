import EbbCore
import SwiftUI

struct CleanupFindingsSummary: View {
    let findings: [FindingView]
    var showsSelection = false
    let availability: CleanupReviewAvailability
    let selectedOutcome: CleanupFindingOutcome?
    let toggleOutcome: (CleanupFindingOutcome) -> Void
    @StateObject private var input = WindowKeyboardInput.State()
    @FocusState private var focusedOutcome: CleanupFindingOutcome?

    var body: some View {
        let counts = Counts(findings)
        let outcomes = counts.outcomes
        let reviewable = outcomes.filter { $0.kind.isReviewable }
        let remaining = outcomes.filter { !$0.kind.isReviewable }
        let inset = CleanupWorkspaceMetrics.inspectorInset
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text(showsSelection ? "Review selection" : "Cleanup summary").font(EbbTheme.title).accessibilityAddTraits(.isHeader)
                Text(showsSelection ? "Estimates for the checked items. Open an action to see its items."
                     : "Choose an action to find its items in the list.")
                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, inset)
            .padding(.vertical, 18)
            WorkspaceDivider()

            WorkspaceScrollView {
                HStack(alignment: .top, spacing: 22) {
                    ringSummary(counts, outcomes: outcomes)
                        .frame(width: 156)
                    VStack(alignment: .leading, spacing: 12) {
                        if reviewable.isEmpty {
                            Text("No proposed changes")
                                .font(EbbTheme.heading).foregroundStyle(EbbTheme.secondary)
                                .accessibilityAddTraits(.isHeader)
                                .padding(.horizontal, 8)
                        } else {
                            group("Proposed actions", outcomes: reviewable)
                        }
                        if !remaining.isEmpty {
                            WorkspaceDivider()
                            group("Stays in place", outcomes: remaining)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }.padding(.horizontal, inset).padding(.vertical, 16)
            }
            WorkspaceDivider()
            Label(availability.locationIssue == nil ? availability.summaryHint : "Review checks current files before proposing a change.",
                  systemImage: "lock.shield")
                .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                .frame(maxWidth: .infinity, minHeight: CleanupWorkspaceMetrics.footerHeight,
                       maxHeight: CleanupWorkspaceMetrics.footerHeight, alignment: .leading)
                .padding(.horizontal, inset)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(WindowKeyboardInput(state: input).frame(width: 0, height: 0).accessibilityHidden(true))
    }

    private func group(_ title: String, outcomes: [Outcome]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 8)
            ForEach(outcomes, content: row)
        }
    }

    private func ringSummary(_ counts: Counts, outcomes: [Outcome]) -> some View {
        return VStack(spacing: 10) {
            ring(outcomes).padding(.bottom, 2)
            VStack(spacing: 3) {
                if showsSelection {
                    Text(DiskFormat.bytes(counts.reviewBytes)).font(EbbTheme.number)
                    Text("Estimated size for review").font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                } else {
                    Text(counts.reviewable.formatted()).font(EbbTheme.heading).monospacedDigit()
                    Text(availability.summaryLabel).font(EbbTheme.caption.weight(.medium)).foregroundStyle(EbbTheme.secondary)
                }
            }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
            if counts.keptWithinReview > 0 {
                let count = counts.keptWithinReview
                Label {
                    Text(count == 1 ? "1 protected location stays in place within these items."
                         : "\(count.formatted()) protected locations stay in place within these items.")
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "lock.shield").accessibilityHidden(true)
                }
                .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                .padding(.top, 4)
            }
        }
    }

    private func ring(_ outcomes: [Outcome]) -> some View {
        let unit = showsSelection ? (findings.count == 1 ? "item" : "items") : (findings.count == 1 ? "finding" : "findings")
        return ZStack {
            Circle().strokeBorder(EbbTheme.line.opacity(0.55), lineWidth: 10)
            ForEach(outcomes) { outcome in
                let inset = outcomes.count > 1 ? min(0.003, (outcome.end - outcome.start) / 8) : 0
                Circle().trim(from: outcome.start + inset, to: outcome.end - inset)
                    .stroke(outcome.kind.tint, lineWidth: 10).rotationEffect(.degrees(-90)).padding(5)
            }
            VStack(spacing: 2) {
                Text(findings.count.formatted()).font(EbbTheme.display).monospacedDigit().lineLimit(1).minimumScaleFactor(0.65)
                Text(unit).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
            }.padding(20)
        }.frame(width: 124, height: 124)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(findings.count.formatted()) \(unit) in this summary")
    }

    private func row(_ outcome: Outcome) -> some View {
        let selected = selectedOutcome == outcome.kind
        return Button { toggleOutcome(outcome.kind) } label: {
            HStack(spacing: 9) {
                Image(systemName: outcome.kind.symbol).font(.system(size: 13, weight: .medium))
                    .foregroundStyle(outcome.kind.tint).frame(width: 20).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(outcome.kind.title).font(EbbTheme.body.weight(.medium))
                        .foregroundStyle(outcome.kind == .permanent ? EbbTheme.warning : EbbTheme.ink)
                    Text(outcome.kind.detail).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                if showsSelection {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(DiskFormat.bytes(outcome.reviewBytes)).font(EbbTheme.body.weight(.semibold)).monospacedDigit()
                        Text("\(outcome.count.formatted()) \(outcome.count == 1 ? "item" : "items")")
                            .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                    }.fixedSize()
                } else {
                    Text(outcome.count.formatted()).font(EbbTheme.heading).monospacedDigit().fixedSize()
                }
                Image(systemName: selected ? "checkmark" : "line.3.horizontal.decrease")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(selected ? outcome.kind.tint : EbbTheme.muted)
                    .frame(width: 12).accessibilityHidden(true)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .frame(minHeight: 36)
        }
        .buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 6, selected: selected, tint: outcome.kind.tint,
                                           focused: input.usesKeyboard && focusedOutcome == outcome.kind))
        .focused($focusedOutcome, equals: outcome.kind).modifier(QuietFocusStyle())
        .accessibilityLabel(outcome.kind.title)
        .accessibilityValue(showsSelection
            ? "\(outcome.count.formatted()) checked · \(DiskFormat.bytes(outcome.reviewBytes)) estimated · \(outcome.kind.detail)"
            : "\(outcome.count.formatted()) · \(outcome.kind.detail)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityHint(selected ? "Show all items in this list." : "Show only items with this outcome.")
        .accessibilityIdentifier("cleanup.summary.\(outcome.kind.rawValue)")
    }

    private struct Outcome: Identifiable {
        let kind: CleanupFindingOutcome
        let count: Int
        let reviewBytes: UInt64
        let start: Double
        let end: Double
        var id: CleanupFindingOutcome { kind }
    }

    private struct Counts {
        var values: [CleanupFindingOutcome: Int] = [:]
        var bytesByAction: [CleanupFindingOutcome: UInt64] = [:]
        var keptWithinReview = 0
        var reviewBytes: UInt64 = 0
        var reviewable: Int { values.reduce(0) { $0 + ($1.key.isReviewable ? $1.value : 0) } }

        var outcomes: [Outcome] {
            let total = Double(max(1, values.values.reduce(0, +)))
            var consumed = 0
            return CleanupFindingOutcome.allCases.compactMap { kind in
                guard let count = values[kind] else { return nil }
                let start = Double(consumed) / total
                consumed += count
                return Outcome(kind: kind, count: count, reviewBytes: bytesByAction[kind, default: 0],
                               start: start, end: Double(consumed) / total)
            }
        }

        init(_ findings: [FindingView]) {
            for finding in findings {
                let kind = CleanupFindingOutcome(finding: finding)
                if kind.isReviewable {
                    keptWithinReview += finding.keptLocations
                    reviewBytes = addingSize(finding.reviewBytes, to: reviewBytes)
                    bytesByAction[kind] = addingSize(finding.reviewBytes, to: bytesByAction[kind, default: 0])
                }
                values[kind, default: 0] += 1
            }
        }

        private func addingSize(_ bytes: UInt64, to total: UInt64) -> UInt64 {
            let (sum, overflow) = total.addingReportingOverflow(bytes)
            return overflow ? .max : sum
        }
    }
}
