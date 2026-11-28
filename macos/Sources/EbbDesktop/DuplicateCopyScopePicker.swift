import SwiftUI

struct DuplicateCopyScopePicker: View {
    @Binding var selection: DuplicateCopyListScope
    let total: Int
    let inReview: Int
    @FocusState private var focusedScope: DuplicateCopyListScope?

    var body: some View {
        HStack(spacing: 2) {
            scope(.all, count: total)
            scope(.inReview, count: inReview)
            scope(.staying, count: total - inReview)
        }.padding(.horizontal, 2)
            .background(EbbTheme.raised, in: RoundedRectangle(cornerRadius: 7))
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Copies shown")
            .accessibilityIdentifier("duplicates.copy-scope")
    }

    private func scope(_ scope: DuplicateCopyListScope, count: Int) -> some View {
        let selected = selection == scope
        return Button { selection = scope } label: {
            HStack(spacing: 4) {
                Text(scope == .all ? "All" : scope.title).lineLimit(1)
                Text(count.formatted()).monospacedDigit().foregroundStyle(selected ? EbbTheme.tide : EbbTheme.secondary)
            }
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity)
            .frame(height: 20)
        }
        .buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 5, selected: selected, showsBorder: true, focused: focusedScope == scope))
        .focused($focusedScope, equals: scope)
        .accessibilityLabel("\(scope.title), \(count.formatted())")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
