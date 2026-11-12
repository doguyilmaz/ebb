import SwiftUI

struct EbbCard<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 16, content: content)
            .padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(EbbTheme.line.opacity(0.6), lineWidth: 0.5))
    }
}
