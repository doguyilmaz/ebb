import SwiftUI

struct BrewUpdateScopeBar: View {
    let counts: BrewUpdateCounts?
    let selection: BrewUpdateScope?
    let earlierInventory: Bool
    let select: (BrewUpdateScope) -> Void
    @FocusState private var focused: BrewUpdateScope?

    var body: some View {
        HStack(spacing: 4) {
            ForEach(BrewUpdateScope.allCases, id: \.self) { scope in
                let selected = selection == scope
                let count = counts?[scope]
                let tint = scope == .needsAttention && (count ?? 0) > 0 ? EbbTheme.warning : EbbTheme.tide
                Button { select(scope) } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(count?.formatted() ?? "—")
                            .font(EbbTheme.heading).monospacedDigit().foregroundStyle(selected ? tint : EbbTheme.ink)
                        Text(scope.rawValue)
                            .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).lineLimit(1)
                    }
                    .padding(.horizontal, 7)
                    .frame(minWidth: scope == .needsAttention ? 116 : 0, maxWidth: .infinity, alignment: .leading)
                    .frame(height: 39)
                }
                .buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 7, selected: selected, tint: tint,
                                                 showsBorder: true, focused: focused == scope))
                .focused($focused, equals: scope)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityLabel("\(scope.rawValue) updates")
                .accessibilityValue(count.map { earlierInventory ? "\($0.formatted()), earlier inventory" : $0.formatted() } ?? "Inventory not read")
            }
        }
        .padding(3)
        .background(EbbTheme.raised, in: RoundedRectangle(cornerRadius: 10))
        .disabled(counts == nil)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Homebrew update scopes")
    }
}
