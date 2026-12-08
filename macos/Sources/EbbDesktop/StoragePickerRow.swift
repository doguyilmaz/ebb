import SwiftUI

struct StoragePickerRow: View {
    let source: StoragePickerSource
    let selected: Bool
    var availability: StoragePickerAvailability = .listed
    var showsKeyboardFocus = false
    let choose: () -> Void
    @FocusState private var focused: Bool

    private var summary: String { availability.title ?? source.summary }

    var body: some View {
        Button(action: choose) {
            HStack(spacing: 12) {
                Image(systemName: source.symbol).font(.system(size: 22, weight: .regular))
                    .foregroundStyle(selected ? EbbTheme.tide : EbbTheme.secondary).frame(width: 30)
                VStack(alignment: .leading, spacing: 4) {
                    Text(source.name).font(.system(size: 14, weight: .medium)).lineLimit(1)
                    Text(summary).font(.system(size: 12))
                        .foregroundStyle(availability == .listed && source.canScan ? EbbTheme.secondary : EbbTheme.orange).lineLimit(1)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? EbbTheme.tide : EbbTheme.line).frame(width: 16)
            }.padding(.horizontal, 12).frame(height: 58)
        }
        .buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 10, selected: selected, focused: showsKeyboardFocus && focused))
            .focused($focused).modifier(QuietFocusStyle()).help(source.path)
            .accessibilityLabel(source.name + ", " + summary)
            .accessibilityValue(selected ? "Selected" : "Not selected")
            .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
