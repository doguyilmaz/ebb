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
                        .background {
                            if selection == mode || focused == mode { RoundedRectangle(cornerRadius: 8).fill(EbbTheme.blue.opacity(selection == mode ? 0.13 : 0.06)) }
                        }.overlay {
                            if #available(macOS 14.0, *), focused == mode {
                                RoundedRectangle(cornerRadius: 8).strokeBorder(EbbTheme.blue, lineWidth: 1)
                            }
                        }.contentShape(RoundedRectangle(cornerRadius: 8))
                }.buttonStyle(.plain).focused($focused, equals: mode).modifier(QuietFocusStyle())
                    .accessibilityLabel(mode.title).accessibilityAddTraits(selection == mode ? [.isSelected] : [])
            }
        }.padding(3).background(EbbTheme.raised, in: RoundedRectangle(cornerRadius: 11))
            .accessibilityElement(children: .contain).accessibilityLabel("Map view")
    }
}
