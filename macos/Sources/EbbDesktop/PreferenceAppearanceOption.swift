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
                ZStack(alignment: .topLeading) {
                    if value == "system" {
                        HStack(spacing: 0) { Color(white: 0.965); Color(white: 0.118) }
                    } else {
                        (value == "dark" ? Color(white: 0.118) : Color(white: 0.965))
                    }
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 3) { ForEach(0..<3) { _ in Circle().fill(Color.gray.opacity(0.5)).frame(width: 4, height: 4) } }
                        HStack(spacing: 7) {
                            VStack(spacing: 5) {
                                ForEach(0..<3) { index in Circle().fill(index == 0 ? EbbTheme.tide : Color.gray.opacity(0.3)).frame(width: 5, height: 5) }
                            }
                            ZStack {
                                Circle().stroke(Color.gray.opacity(0.15), lineWidth: 4)
                                Circle().trim(from: 0.02, to: 0.61).stroke(EbbTheme.tide, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                                Circle().trim(from: 0.66, to: 0.89).stroke(EbbTheme.palette[0], style: StrokeStyle(lineWidth: 4, lineCap: .round))
                            }.frame(width: 27, height: 27).rotationEffect(.degrees(-90))
                            VStack(alignment: .leading, spacing: 5) {
                                Capsule().fill(Color.gray.opacity(0.4)).frame(height: 4)
                                Capsule().fill(Color.gray.opacity(0.2)).frame(height: 4)
                            }
                        }
                    }.padding(10)
                }.frame(height: 68).clipShape(RoundedRectangle(cornerRadius: 7))
                    .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(EbbTheme.line, lineWidth: 0.5))
                HStack(spacing: 5) {
                    Text(title).font(.system(size: 14, weight: selected ? .semibold : .regular))
                    if selected { Image(systemName: "checkmark.circle.fill").font(.system(size: 12)).foregroundStyle(EbbTheme.tide) }
                }.frame(height: 18)
            }.padding(8).frame(maxWidth: .infinity)
        }.buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 10, selected: selected, tint: EbbTheme.tide, selectedFillOpacity: 0.08, focused: focused))
            .focused($focused).modifier(QuietFocusStyle())
            .accessibilityLabel(title + " appearance").accessibilityValue(selected ? "Selected" : "")
    }
}
