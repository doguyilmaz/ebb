import SwiftUI

struct ExplorerModePicker: View {
    @Binding var selection: ExplorerMode
    var modes: [ExplorerMode] = ExplorerMode.allCases
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var highlight

    var body: some View {
        HStack(spacing: 3) {
            ForEach(modes) { mode in
                Button {
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) { selection = mode }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: mode.symbol).font(.system(size: 13, weight: .medium))
                        Text(mode.rawValue).font(.system(size: 13, weight: .medium))
                    }.padding(.horizontal, 10).frame(height: 30)
                        .foregroundStyle(selection == mode ? EbbTheme.blue : EbbTheme.muted)
                        .background {
                            if selection == mode { RoundedRectangle(cornerRadius: 8).fill(EbbTheme.blue.opacity(0.13)).matchedGeometryEffect(id: "mode", in: highlight) }
                        }.contentShape(RoundedRectangle(cornerRadius: 8))
                }.buttonStyle(.plain).accessibilityLabel(mode.rawValue).accessibilityAddTraits(selection == mode ? [.isSelected] : [])
            }
        }.padding(3).background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 11))
            .accessibilityElement(children: .contain).accessibilityLabel("Map view")
    }
}
