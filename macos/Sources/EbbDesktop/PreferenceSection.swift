import SwiftUI

struct PreferenceSection<Content: View>: View {
    let title: String
    let symbol: String
    var fillHeight = false
    var scope: String? = nil
    @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Image(systemName: symbol).font(.system(size: 16, weight: .medium)).foregroundStyle(EbbTheme.tide)
                    .frame(width: 24, height: 24)
                    .accessibilityHidden(true)
                Text(title).font(EbbTheme.heading).lineLimit(1).layoutPriority(1)
                    .accessibilityAddTraits(.isHeader)
                if let scope {
                    Spacer(minLength: 8)
                    Text(scope).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).lineLimit(1)
                }
            }
            content()
        }.padding(20).frame(minWidth: 0, maxWidth: .infinity, maxHeight: fillHeight ? .infinity : nil, alignment: .topLeading)
            .background(EbbTheme.paper, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(EbbTheme.line.opacity(0.7), lineWidth: 0.5))
    }
}
