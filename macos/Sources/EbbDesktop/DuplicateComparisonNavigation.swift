import SwiftUI

struct DuplicateComparisonNavigation: View {
    enum Subject { case extraCopy, match }
    let subject: Subject
    let position: Int
    let count: Int
    var isAvailable = true
    let move: (Bool) -> Void
    @FocusState private var focusedDirection: Bool?

    var body: some View {
        HStack(spacing: 4) {
            stepButton(forward: false, available: isAvailable && position > 1)
            ZStack {
                Text(countLabel(count)).hidden().accessibilityHidden(true)
                Text(countLabel(position))
            }
                .font(EbbTheme.caption.weight(.medium)).monospacedDigit()
                .foregroundStyle(EbbTheme.secondary).fixedSize()
            stepButton(forward: true, available: isAvailable && position < count)
        }
        .padding(.horizontal, 2)
        .background(EbbTheme.raised, in: RoundedRectangle(cornerRadius: 6))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(subject == .match ? "Choose match" : "Choose comparison copy")
    }

    private func countLabel(_ index: Int) -> String {
        let title = subject == .match ? "Match" : "Extra copy"
        return "\(title) \(index.formatted()) of \(count.formatted())"
    }

    private func stepButton(forward: Bool, available: Bool) -> some View {
        let name = subject == .match ? "match" : "comparison copy"
        let label = (forward ? "Next " : "Previous ") + name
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
