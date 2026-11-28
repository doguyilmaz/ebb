import SwiftUI

struct PlanReviewSummary: View {
    let tallies: [PlanReviewTally]
    let bytes: UInt64
    let completed: Bool
    var jump: ((PlanReviewAction) -> Void)?
    var jumpDisabled = false
    var unavailableActions: Set<PlanReviewAction> = []
    @FocusState private var focusedAction: PlanReviewAction?
    @StateObject private var input = WindowKeyboardInput.State()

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
                Text(DiskFormat.bytes(bytes)).font(EbbTheme.number)
                Text(completed ? "Completed item size" : "Planned item size")
                    .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
            }
            .frame(width: 142, alignment: .trailing)
            .accessibilityElement(children: .combine)
            .help(completed ? "Reported sizes for completed actions, including files moved to Trash."
                  : "Estimated size of the files in planned actions.")
        }
        .padding(.horizontal, 16)
        .frame(height: 66)
        .modifier(StorageWorkspacePanel())
        .background {
            if jump != nil { WindowKeyboardInput(state: input).frame(width: 0, height: 0).accessibilityHidden(true) }
        }
    }

    @ViewBuilder private func tallyView(_ tally: PlanReviewTally) -> some View {
        let label = "\(tally.count.formatted()) \(tally.title)"
        if let jump, let action = tally.action {
            Button { jump(action) } label: {
                tallyLabel(tally, navigates: true)
                    .padding(.horizontal, 7).padding(.vertical, 3)
            }
            .buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 6, focused: input.usesKeyboard && focusedAction == action))
            .focused($focusedAction, equals: action)
            .modifier(QuietFocusStyle())
            .disabled(jumpDisabled || unavailableActions.contains(action))
            .accessibilityLabel(label)
            .accessibilityHint(unavailableActions.contains(action) ? "No matches in this group." : "Show these items in the list below.")
            .accessibilityIdentifier("review.action.\(action.rawValue)")
        } else {
            tallyLabel(tally, navigates: false)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label)
        }
    }

    private func tallyLabel(_ tally: PlanReviewTally, navigates: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(tally.count.formatted()).font(EbbTheme.heading).monospacedDigit()
                if navigates {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .semibold)).foregroundStyle(EbbTheme.tide)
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
