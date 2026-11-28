import SwiftUI

struct EbbSettingRow<Content: View>: View {
    let title: String
    let detail: String
    var issue: String? = nil
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(EbbTheme.body.weight(.medium))
                Text(issue ?? detail).font(EbbTheme.caption)
                    .foregroundStyle(issue == nil ? EbbTheme.secondary : EbbTheme.warning)
                    .lineLimit(2).frame(height: 34, alignment: .topLeading)
            }.frame(maxWidth: .infinity, alignment: .leading)
            content().frame(height: 28, alignment: .center).fixedSize(horizontal: true, vertical: false)
        }.frame(minHeight: 64, alignment: .topLeading)
    }
}
