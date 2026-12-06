import SwiftUI

struct PlanReviewSummary: View {
    let tallies: [PlanReviewTally]
    let bytes: UInt64?
    let completed: Bool
    var jump: ((PlanReviewAction) -> Void)?
    var jumpDisabled = false
    var unavailableActions: Set<PlanReviewAction> = []
    var selectOutcome: ((PlanReviewOutcome) -> Void)?
    var selectedOutcome: PlanReviewOutcome?
    var availableOutcomes: Set<PlanReviewOutcome> = []
    @FocusState private var focusedTally: String?
    @StateObject private var input = WindowKeyboardInput.State()

    private var trashSize: Bool {
        if completed {
            return tallies.contains { $0.outcome == .trashed } && !tallies.contains { $0.outcome == .completed }
        }
        return tallies.contains { $0.action == .trash } && tallies.allSatisfy { $0.action == .trash || $0.action == .kept }
    }

    private var sizeTitle: String {
        if bytes == nil { return "Size unavailable" }
        if trashSize { return completed ? "Trashed item size" : "Size going to Trash" }
        return completed ? "Completed item size" : "Planned item size"
    }

    var body: some View {
        HStack(spacing: 18) {
            if tallies.isEmpty {
                Text(completed ? "No completed actions" : "No planned actions")
                    .foregroundStyle(EbbTheme.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    composition
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(tallies, id: \.title) { tally in
                            tallyView(tally)
                        }
                    }
                }
            }
            WorkspaceDivider(axis: .vertical).frame(height: 36)
            VStack(alignment: .trailing, spacing: 2) {
                Text(bytes.map { DiskFormat.bytes($0) } ?? "—").font(EbbTheme.number)
                Text(sizeTitle)
                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
            }
            .frame(width: 142, alignment: .trailing)
            .accessibilityElement(children: .combine)
            .help(bytes == nil ? "The reviewed items could not be sized separately from the items staying in Trash." : trashSize ? "These files still use disk space in Trash." :
                  completed ? "Reported sizes for completed actions, including files moved to Trash." :
                  "Estimated size of the files in planned actions.")
        }
        .padding(.horizontal, 16)
        .frame(height: 66)
        .modifier(StorageWorkspacePanel())
        .background {
            if jump != nil || selectOutcome != nil {
                WindowKeyboardInput(state: input).frame(width: 0, height: 0).accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder private func tallyView(_ tally: PlanReviewTally) -> some View {
        let label = "\(tally.count.formatted()) \(tally.title)"
        if let jump, let action = tally.action {
            let unavailable = unavailableActions.contains(action)
            tallyButton(tally, label: label, id: "review.action.\(action.rawValue)", symbol: "chevron.down",
                        disabled: jumpDisabled || unavailable,
                        hint: unavailable ? "No matches in this group." : "Show these items in the list below.") { jump(action) }
        } else if let selectOutcome, let outcome = tally.outcome, availableOutcomes.contains(outcome) {
            let selected = selectedOutcome == outcome
            tallyButton(tally, label: label, id: "review.outcome.\(outcome.rawValue)",
                        symbol: selected ? "checkmark" : "line.3.horizontal.decrease", selected: selected, disabled: jumpDisabled,
                        hint: selected ? "Show all results." : "Show only results with this outcome.") { selectOutcome(outcome) }
        } else {
            tallyLabel(tally, symbol: nil)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label)
        }
    }

    private func tallyButton(_ tally: PlanReviewTally, label: String, id: String, symbol: String, selected: Bool = false,
                             disabled: Bool, hint: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            tallyLabel(tally, symbol: symbol).padding(.horizontal, 7).padding(.vertical, 3)
        }
        .buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 6, selected: selected, focused: input.usesKeyboard && focusedTally == id))
        .focused($focusedTally, equals: id)
        .modifier(QuietFocusStyle())
        .disabled(disabled)
        .accessibilityLabel(label)
        .accessibilityHint(hint)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    private func tallyLabel(_ tally: PlanReviewTally, symbol: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(tally.count.formatted()).font(EbbTheme.heading).monospacedDigit()
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 9, weight: .semibold)).foregroundStyle(EbbTheme.tide)
                        .frame(width: 12)
                        .accessibilityHidden(true)
                }
            }
            Text(tally.title).font(EbbTheme.caption)
                .foregroundStyle(tally.tone == .caution ? EbbTheme.warning : EbbTheme.secondary)
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private var composition: some View {
        let total = tallies.reduce(CGFloat.zero) { $0 + CGFloat($1.count) }
        return GeometryReader { geometry in
            HStack(spacing: 0) {
                ForEach(tallies, id: \.title) { tally in
                    Rectangle().fill(color(for: tally.tone))
                        .frame(width: geometry.size.width * (CGFloat(tally.count) / total))
                }
            }
            .clipShape(Capsule())
        }
        .frame(height: 4)
        .accessibilityHidden(true)
    }

    private func color(for tone: PlanReviewTally.Tone) -> Color {
        switch tone {
        case .action: EbbTheme.tide
        case .kept: EbbTheme.control
        case .caution: EbbTheme.warning
        }
    }
}
