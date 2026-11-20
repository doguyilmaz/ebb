import SwiftUI

struct ExplorerModePicker: View {
    @Binding var selection: ExplorerMode
    var modes: [ExplorerMode] = ExplorerMode.allCases
    @FocusState private var focused: ExplorerMode?

    var body: some View {
        HStack(spacing: 3) {
            ForEach(modes) { mode in
                Button {
                    selection = mode
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: mode.symbol).font(.system(size: 13, weight: .medium))
                        Text(mode.title).font(.system(size: 13, weight: .medium))
                    }.padding(.horizontal, 10).frame(height: 30)
                        .foregroundStyle(selection == mode ? EbbTheme.blue : EbbTheme.muted)
                }.buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 8, selected: selection == mode, tint: EbbTheme.blue, selectedFillOpacity: 0.13, hoverFill: EbbTheme.blue.opacity(0.06), pressedFill: EbbTheme.blue.opacity(0.16), focused: focused == mode))
                    .focused($focused, equals: mode).modifier(QuietFocusStyle())
                    .accessibilityLabel(mode.title).accessibilityAddTraits(selection == mode ? [.isSelected] : [])
            }
        }.padding(3).background(EbbTheme.raised, in: RoundedRectangle(cornerRadius: 11))
            .accessibilityElement(children: .contain).accessibilityLabel("Map view")
    }
}
