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
                    }.padding(.horizontal, 10).frame(height: 24)
                        .foregroundStyle(selection == mode ? EbbTheme.tide : EbbTheme.muted)
                }.buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 7, selected: selection == mode, selectedFillOpacity: 0.12, focused: focused == mode))
                    .focused($focused, equals: mode).modifier(QuietFocusStyle())
                    .accessibilityLabel(mode.title).accessibilityAddTraits(selection == mode ? [.isSelected] : [])
            }
        }.padding(2).background(EbbTheme.raised, in: RoundedRectangle(cornerRadius: 9))
            .accessibilityElement(children: .contain).accessibilityLabel("Map view")
    }
}
