import SwiftUI

struct DuplicateComparisonNavigation: View {
    enum Subject {
        case extraCopy, match, candidate, filteredResult

        var title: String {
            switch self {
            case .extraCopy: "Extra copy"
            case .match: "Match"
            case .candidate: "Candidate"
            case .filteredResult: "Result"
            }
        }
        var actionName: String { self == .extraCopy ? "comparison copy" : title.lowercased() }
    }
    let subject: Subject
    let position: Int
    let count: Int
    var isAvailable = true
    var compactCounter = false
    var find: (() -> Void)?
    let move: (Bool) -> Void
    @FocusState private var focusedDirection: Bool?

    @FocusState private var finderFocused: Bool

    var body: some View {
        HStack(spacing: 4) {
            stepButton(forward: false, available: isAvailable && position > 1)
            if let find {
                Button(action: find) {
                    HStack(spacing: 3) {
                        counterLabel
                        Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
                    }.foregroundStyle(EbbTheme.tide)
                }
                .buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 4, focused: finderFocused))
                .focused($finderFocused)
                .disabled(!isAvailable)
                .accessibilityLabel("Find a comparison copy")
                .accessibilityValue(countLabel(position))
                .help("Choose a copy by name or folder")
            } else {
                counterLabel
            }
            stepButton(forward: true, available: isAvailable && position < count)
        }
        .padding(.horizontal, 2)
        .background(EbbTheme.raised, in: RoundedRectangle(cornerRadius: 6))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Choose " + subject.actionName)
    }

    private var counterLabel: some View {
        ZStack {
            Text(counter(count)).hidden().accessibilityHidden(true)
            Text(counter(position)).accessibilityLabel(countLabel(position))
        }.font(EbbTheme.caption.weight(.medium)).monospacedDigit()
            .fixedSize()
    }

    private func countLabel(_ index: Int) -> String {
        "\(subject.title) \(index.formatted()) of \(count.formatted())"
    }

    private func counter(_ index: Int) -> String {
        compactCounter ? "\(index.formatted()) / \(count.formatted())" : countLabel(index)
    }

    private func stepButton(forward: Bool, available: Bool) -> some View {
        let label = (forward ? "Next " : "Previous ") + subject.actionName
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
