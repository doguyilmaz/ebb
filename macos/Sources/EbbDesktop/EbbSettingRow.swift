import SwiftUI

struct EbbSettingRow<Content: View>: View {
    let title: String
    let detail: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(alignment: .center, spacing: 22) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title).font(EbbTheme.strong(12))
                Text(detail).font(EbbTheme.body(10)).foregroundStyle(EbbTheme.muted)
            }.frame(width: 205, alignment: .leading)
            content().frame(maxWidth: .infinity, alignment: .leading)
        }.padding(.vertical, 12)
    }
}
