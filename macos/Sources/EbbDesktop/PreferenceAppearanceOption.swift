import SwiftUI

struct PreferenceAppearanceOption: View {
    let value: String
    let title: String
    @Binding var selection: String
    @FocusState private var focused: Bool
    private var selected: Bool { selection == value }
    var body: some View {
        Button { selection = value } label: {
            VStack(spacing: 10) {
                ZStack {
                    preview(dark: value == "dark")
                    if value == "system" {
                        preview(dark: true).mask(HStack(spacing: 0) { Color.clear; Color.black })
                    }
                }.frame(height: 68).clipShape(RoundedRectangle(cornerRadius: 7))
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(EbbTheme.line, lineWidth: 0.5))
                    .accessibilityHidden(true)
                HStack(spacing: 5) {
                    Text(title).font(.system(size: 14, weight: selected ? .semibold : .regular))
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 12)).foregroundStyle(EbbTheme.tide)
                        .opacity(selected ? 1 : 0).accessibilityHidden(true)
                }.frame(height: 18)
            }.padding(8).frame(maxWidth: .infinity)
        }.buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 10, selected: selected, tint: EbbTheme.tide, selectedFillOpacity: 0.08, focused: focused))
            .focused($focused).modifier(QuietFocusStyle())
            .accessibilityLabel(title + " appearance").accessibilityValue(selected ? "Selected" : "")
    }

    private func preview(dark: Bool) -> some View {
        let ink = dark ? Color.white : .black
        let accent = Color(nsColor: EbbTheme.resolved(EbbTheme.nativeTide, dark: dark))
        let workspace = Color(nsColor: EbbTheme.resolved(EbbTheme.nativePanel, dark: dark))
        let rail = Color(nsColor: EbbTheme.resolved(EbbTheme.nativeRaised, dark: dark))
        return HStack(spacing: 0) {
            VStack(spacing: 5) {
                Circle().strokeBorder(accent, lineWidth: 1.5).frame(width: 8, height: 8).padding(.bottom, 3)
                ForEach(0..<3) { _ in Capsule().fill(ink.opacity(0.22)).frame(width: 9, height: 2) }
                Spacer(minLength: 0)
            }.padding(.top, 9).frame(width: 20).frame(maxHeight: .infinity).background(rail)
            VStack(alignment: .leading, spacing: 7) {
                Capsule().fill(ink.opacity(0.42)).frame(width: 25, height: 3)
                HStack(spacing: 6) {
                    ZStack {
                        Circle().strokeBorder(ink.opacity(0.13), lineWidth: 3)
                        Circle().trim(from: 0.03, to: 0.72)
                            .stroke(accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    }.frame(width: 23, height: 23).rotationEffect(.degrees(-90))
                    VStack(spacing: 5) {
                        Capsule().fill(ink.opacity(0.28)).frame(height: 3)
                        Capsule().fill(ink.opacity(0.12)).frame(height: 3)
                    }
                }.padding(5).background(ink.opacity(0.045), in: RoundedRectangle(cornerRadius: 5))
            }.padding(7).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }.background(workspace)
    }
}
