import SwiftUI

struct DuplicateComparisonNavigation: View {
    let pair: DuplicateComparisonPair
    let move: (Bool) -> Void
    @FocusState private var focusedDirection: Bool?

    var body: some View {
        HStack(spacing: 4) {
            stepButton(forward: false, available: pair.previousPath != nil)
            ZStack {
                Text(countLabel(pair.extraCount)).hidden().accessibilityHidden(true)
                Text(countLabel(pair.position))
            }
                .font(EbbTheme.caption.weight(.medium)).monospacedDigit()
                .foregroundStyle(EbbTheme.secondary).fixedSize()
            stepButton(forward: true, available: pair.nextPath != nil)
        }
        .padding(.horizontal, 2)
        .background(EbbTheme.raised, in: RoundedRectangle(cornerRadius: 6))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Choose comparison copy")
    }

    private func countLabel(_ index: Int) -> String {
        "Extra copy \(index.formatted()) of \(pair.extraCount.formatted())"
    }

    private func stepButton(forward: Bool, available: Bool) -> some View {
        let label = forward ? "Next comparison copy" : "Previous comparison copy"
        return Button { move(forward) } label: {
            Image(systemName: forward ? "chevron.right" : "chevron.left")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(available ? EbbTheme.tide : EbbTheme.muted)
                .frame(width: 24, height: 20)
        }
        .buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 4, focused: focusedDirection == forward))
        .focused($focusedDirection, equals: forward)
        .disabled(!available)
        .accessibilityLabel(label)
        .help(label)
    }
}
