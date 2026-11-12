import SwiftUI

struct EbbCheckBox: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Button { isOn.toggle() } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 5).fill(isOn ? EbbTheme.ink : EbbTheme.panel)
                RoundedRectangle(cornerRadius: 5).stroke(isOn ? EbbTheme.ink : EbbTheme.control, lineWidth: 1.5)
                if isOn { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(EbbTheme.panel) }
            }.frame(width: 19, height: 19).padding(3).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(title).accessibilityValue(isOn ? "Selected" : "Not selected")
    }
}
