import SwiftUI

struct PreferenceSection<Content: View>: View {
    let title: String
    let symbol: String
    var tint: Color = EbbTheme.tide
    var fillHeight = false
    @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 10) {
                Image(systemName: symbol).font(.system(size: 16, weight: .medium)).foregroundStyle(tint)
                    .frame(width: 30, height: 30).background(tint.opacity(0.09), in: RoundedRectangle(cornerRadius: 8))
                    .accessibilityHidden(true)
                Text(title).font(.system(size: 17, weight: .semibold))
            }
            content()
        }.padding(20).frame(maxWidth: .infinity, maxHeight: fillHeight ? .infinity : nil, alignment: .topLeading)
            .background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(EbbTheme.line.opacity(0.7), lineWidth: 0.5))
    }
}
