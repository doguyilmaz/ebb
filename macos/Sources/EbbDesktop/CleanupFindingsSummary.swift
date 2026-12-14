import EbbCore
import SwiftUI

struct CleanupFindingsSummary: View {
    private let counts: Counts
    let showsSelection: Bool
    let showSelected: (() -> Void)?
    let availability: CleanupReviewAvailability
    let selectedOutcome: CleanupFindingOutcome?
    let toggleOutcome: (CleanupFindingOutcome) -> Void
    @State private var hoveredOutcome: CleanupFindingOutcome?
    @State private var showsHelp = false
    @StateObject private var input = WindowKeyboardInput.State()
    @FocusState private var focusedOutcome: CleanupFindingOutcome?

    init(findings: [FindingView], showsSelection: Bool, visibleIDs: Set<String>?, showSelected: (() -> Void)?,
         availability: CleanupReviewAvailability, selectedOutcome: CleanupFindingOutcome?,
         toggleOutcome: @escaping (CleanupFindingOutcome) -> Void) {
        counts = Counts(findings, visibleIDs: visibleIDs)
        self.showsSelection = showsSelection
        self.showSelected = showSelected
        self.availability = availability
        self.selectedOutcome = selectedOutcome
        self.toggleOutcome = toggleOutcome
    }

    var body: some View {
        let outcomes = counts.outcomes
        let reviewable = outcomes.filter { $0.kind.isReviewable }
        let remaining = outcomes.filter { !$0.kind.isReviewable }
        let inset = CleanupWorkspaceMetrics.inspectorInset
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                actionRing(reviewable)
                VStack(alignment: .leading, spacing: 4) {
                    Text(showsSelection ? "Your selection" : "Cleanup summary").font(EbbTheme.title).accessibilityAddTraits(.isHeader)
                    Text(showsSelection ? "Checked items across all filters." : "Choose an action to filter the list.")
                        .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button { showsHelp.toggle() } label: {
                    Image(systemName: "questionmark.circle").font(.system(size: 16)).frame(width: 28, height: 28)
                }
                .buttonStyle(.borderless).foregroundStyle(EbbTheme.secondary)
                .help("How cleanup works").accessibilityLabel("How cleanup works")
                .popover(isPresented: $showsHelp) { steps.padding(16).frame(width: 305) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, inset)
            .padding(.vertical, 18)
            WorkspaceDivider()

            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    total(counts)
                    if counts.outsideCount > 0 {
                        outsideSelection(counts)
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        if reviewable.isEmpty {
                            Text("No proposed changes")
                                .font(EbbTheme.heading).foregroundStyle(EbbTheme.secondary)
                                .accessibilityAddTraits(.isHeader)
                                .padding(.horizontal, 8)
                        } else {
                            group("What happens", outcomes: reviewable, total: counts.reviewBytes)
                        }
                        if !remaining.isEmpty {
                            WorkspaceDivider()
                            group("Stays in place", outcomes: remaining)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, inset).padding(.vertical, 16)
            }
            WorkspaceDivider()
            Label(availability.locationIssue == nil ? availability.summaryHint : "Current files are checked again before anything is removed.",
                  systemImage: "lock.shield")
                .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                .frame(maxWidth: .infinity, minHeight: CleanupWorkspaceMetrics.footerHeight,
                       maxHeight: CleanupWorkspaceMetrics.footerHeight, alignment: .leading)
                .padding(.horizontal, inset)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(WindowKeyboardInput(state: input).frame(width: 0, height: 0).accessibilityHidden(true))
    }

    private func outsideSelection(_ counts: Counts) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Label("\(counts.outsideCount.formatted()) outside this filter", systemImage: "line.3.horizontal.decrease.circle")
                    .font(EbbTheme.body.weight(.medium)).foregroundStyle(EbbTheme.warning)
                Spacer(minLength: 0)
                if let showSelected {
                    Button("See all selected", action: showSelected)
                        .buttonStyle(.borderless).foregroundStyle(EbbTheme.tide).fixedSize()
                }
            }
            ForEach(counts.outside, id: \.id) { item in
                HStack(spacing: 10) {
                    let action = CleanupFindingOutcome(finding: item)
                    Image(systemName: action.symbol).foregroundStyle(action.tint).accessibilityHidden(true)
                    Text(item.title).lineLimit(1).truncationMode(.middle).help(item.title)
                    Spacer(minLength: 0)
                    Text(action.title).foregroundStyle(action.tint).fixedSize()
                    Text(DiskFormat.bytes(item.reviewBytes)).monospacedDigit().fixedSize()
                }.accessibilityElement(children: .combine)
            }
            if counts.outsideCount > counts.outside.count {
                Text("And \((counts.outsideCount - counts.outside.count).formatted()) more")
                    .foregroundStyle(EbbTheme.secondary)
            }
        }.font(EbbTheme.caption).padding(.horizontal, 8)
    }

    private func group(_ title: String, outcomes: [Outcome], total: UInt64 = 0) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 8)
            ForEach(outcomes) { row($0, total: total) }
        }
    }

    private func total(_ counts: Counts) -> some View {
        let count = counts.reviewable
        return VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(DiskFormat.bytes(counts.reviewBytes)).font(EbbTheme.number)
                    Text("\(showsSelection ? "Estimated total" : availability.summaryLabel) · \(count.formatted()) \(count == 1 ? "suggestion" : "suggestions")")
                        .font(EbbTheme.caption.weight(.medium)).foregroundStyle(EbbTheme.secondary)
                }
                Spacer(minLength: 0)
                if let trash = counts.bytesByAction[.trash] {
                    let onlyTrash = counts.values[.trash] == count
                    VStack(alignment: .trailing, spacing: 5) {
                        Text(onlyTrash ? "0 B" : DiskFormat.bytes(trash)).font(EbbTheme.number)
                        Text(onlyTrash ? "Freed immediately" : "Held until Trash is emptied")
                            .font(EbbTheme.caption.weight(.medium)).foregroundStyle(EbbTheme.secondary)
                    }.fixedSize()
                }
            }
            if counts.values[.trash] == count, let trash = counts.bytesByAction[.trash], trash > 0 {
                Label("Empty Trash later to free up to \(DiskFormat.bytes(trash)).", systemImage: "trash")
                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).padding(.top, 8)
            }
            if counts.keptWithinReview > 0 {
                let kept = counts.keptWithinReview
                Label {
                    Text(kept == 1 ? "1 protected location stays in place within these items."
                         : "\(kept.formatted()) protected locations stay in place within these items.")
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "lock.shield").accessibilityHidden(true)
                }
                .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                .padding(.top, 6)
            }
        }
        .padding(.horizontal, 8)
        .accessibilityElement(children: .combine)
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("How removing works").font(EbbTheme.heading).accessibilityAddTraits(.isHeader)
            step(1, "Choose items.", "Open a row to check its files.")
            step(2, "Review.", "See every location and the proposed action.")
            step(3, "Confirm.", "Only moves to Trash can be undone.")
        }
        .padding(.horizontal, 8)
    }

    private func step(_ number: Int, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(number.formatted()).font(EbbTheme.caption.weight(.semibold)).monospacedDigit()
                .foregroundStyle(EbbTheme.secondary).frame(width: 18, height: 18)
                .background(Circle().fill(EbbTheme.line.opacity(0.55)))
                .accessibilityHidden(true)
            (Text(title).font(EbbTheme.body.weight(.medium)).foregroundColor(EbbTheme.ink)
                + Text(" " + detail).font(EbbTheme.body).foregroundColor(EbbTheme.secondary))
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func actionRing(_ outcomes: [Outcome]) -> some View {
        let slices = CleanupSizeSlice.distribution(outcomes.map { ($0.kind, $0.reviewBytes) })
        let active = input.usesKeyboard ? focusedOutcome : hoveredOutcome
        let highlight = slices.first { $0.kind == active }?.kind
        return ZStack {
            Circle().stroke(EbbTheme.line, lineWidth: 4)
            ForEach(slices) { slice in
                Circle().trim(from: slice.start, to: slice.end)
                    .stroke(slice.kind.tint, lineWidth: highlight == slice.kind ? 6 : 4)
                    .rotationEffect(.degrees(-90))
            }
            Image(systemName: highlight?.symbol ?? (showsSelection ? "checklist" : "list.bullet"))
                .font(.system(size: 15, weight: .medium)).foregroundStyle(highlight?.tint ?? EbbTheme.ink)
        }
        .frame(width: 40, height: 40)
        .padding(3)
        .accessibilityHidden(true)
        .help("Share of estimated size by action")
    }

    private func row(_ outcome: Outcome, total: UInt64) -> some View {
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
                if total > 0 {
                    let share = min(1, CGFloat(outcome.reviewBytes) / CGFloat(total))
                    Capsule().fill(EbbTheme.line)
                        .overlay(alignment: .leading) {
                            Capsule().fill(outcome.kind.tint).frame(width: 72 * share)
                        }
                        .frame(width: 72, height: 5)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .trailing, spacing: 1) {
                    if outcome.kind.isReviewable {
                        Text(DiskFormat.bytes(outcome.reviewBytes)).font(EbbTheme.body.weight(.semibold)).monospacedDigit()
                    }
                    Text("\(outcome.count.formatted()) \(outcome.count == 1 ? "suggestion" : "suggestions")")
                        .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                }.fixedSize().frame(minWidth: 106, alignment: .trailing)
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
        .onHover { inside in
            if inside { hoveredOutcome = outcome.kind }
            else if hoveredOutcome == outcome.kind { hoveredOutcome = nil }
        }
        .focused($focusedOutcome, equals: outcome.kind).modifier(QuietFocusStyle())
        .accessibilityLabel(outcome.kind.title)
        .accessibilityValue("\(outcome.count.formatted()) \(showsSelection ? "checked" : "suggested") · \(DiskFormat.bytes(outcome.reviewBytes)) estimated · \(outcome.kind.detail)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityHint(selected ? "Show all items in this list." : "Show only items with this outcome.")
        .accessibilityIdentifier("cleanup.summary.\(outcome.kind.rawValue)")
    }

    private struct Outcome: Identifiable {
        let kind: CleanupFindingOutcome
        let count: Int
        let reviewBytes: UInt64
        var id: CleanupFindingOutcome { kind }
    }

    private struct Counts {
        var values: [CleanupFindingOutcome: Int] = [:]
        var bytesByAction: [CleanupFindingOutcome: UInt64] = [:]
        var keptWithinReview = 0
        var reviewBytes: UInt64 = 0
        var reviewable: Int { values.reduce(0) { $0 + ($1.key.isReviewable ? $1.value : 0) } }

        var outcomes: [Outcome] {
            CleanupFindingOutcome.allCases.compactMap { kind in
                values[kind].map { Outcome(kind: kind, count: $0, reviewBytes: bytesByAction[kind, default: 0]) }
            }
        }

        var outsideCount = 0
        var outside: [FindingView] = []

        init(_ findings: [FindingView], visibleIDs: Set<String>?) {
            for finding in findings {
                let kind = CleanupFindingOutcome(finding: finding)
                if kind.isReviewable {
                    if let visibleIDs, !visibleIDs.contains(finding.id) {
                        outsideCount += 1
                        if outside.count < 2 { outside.append(finding) }
                    }
                    keptWithinReview += finding.keptLocations
                    reviewBytes = reviewBytes.addingBytes(finding.reviewBytes)
                    bytesByAction[kind] = bytesByAction[kind, default: 0].addingBytes(finding.reviewBytes)
                }
                values[kind, default: 0] += 1
            }
        }
    }
}
