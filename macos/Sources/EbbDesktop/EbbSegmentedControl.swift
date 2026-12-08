import SwiftUI

struct EbbSegmentedControl<Option: Hashable>: View {
    let label: String
    @Binding var selection: Option
    let options: [Option]
    var compact = false
    var showsFocus = true
    let title: (Option) -> String
    @Environment(\.isEnabled) private var isEnabled
    @FocusState private var focused: Option?

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                let selected = selection == option
                Button { selection = option } label: {
                    Text(title(option))
                        .font(.system(size: compact ? 12 : 13, weight: .medium))
                        .lineLimit(1)
                        .padding(.horizontal, 3)
                        .frame(maxWidth: .infinity)
                        .frame(height: compact ? 20 : 24)
                        .foregroundStyle(selected ? EbbTheme.tide : EbbTheme.muted)
                }
                .buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 6, selected: selected, selectedFillOpacity: 0.14,
                                                   showsBorder: true, focused: showsFocus && focused == option))
                .focused($focused, equals: option)
                .modifier(QuietFocusStyle())
                .accessibilityAddTraits(selected ? [.isSelected] : [])
            }
        }
        .padding(2)
        .background(EbbTheme.raised, in: RoundedRectangle(cornerRadius: 8))
        .opacity(isEnabled ? 1 : 0.5)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
        .onMoveCommand { direction in move(direction) }
    }

    private func move(_ direction: MoveCommandDirection) {
        guard isEnabled, let focused, let index = options.firstIndex(of: focused) else { return }
        let step: Int
        switch direction {
        case .left: step = -1
        case .right: step = 1
        default: return
        }
        let next = index + step
        guard options.indices.contains(next) else { return }
        selection = options[next]
        self.focused = options[next]
    }
}
