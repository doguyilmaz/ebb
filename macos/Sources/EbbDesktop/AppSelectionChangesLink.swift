import SwiftUI

struct AppSelectionChangesLink: View {
    let title: String
    let focus: FocusState<AppInspectionEvidencePage?>.Binding
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 5) {
                Text(title).font(EbbTheme.caption.weight(.medium))
                Image(systemName: "chevron.right").font(.system(size: 8, weight: .semibold)).accessibilityHidden(true)
            }
            .foregroundStyle(EbbTheme.tide)
            .padding(.horizontal, 4).frame(height: 18)
        }
        .buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 4, focused: focus.wrappedValue == .selectionChanges))
        .focused(focus, equals: .selectionChanges)
        .fixedSize()
        .accessibilityHint("Show which locations were deselected and why.")
    }
}
