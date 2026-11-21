import SwiftUI

struct EbbPageHeading: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(EbbTheme.title)
            Text(subtitle).font(EbbTheme.caption).foregroundStyle(EbbTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
