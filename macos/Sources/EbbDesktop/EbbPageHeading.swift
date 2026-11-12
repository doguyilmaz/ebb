import SwiftUI

struct EbbPageHeading: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(EbbTheme.strong(24)).tracking(-0.4)
            Text(subtitle).font(EbbTheme.body(12)).foregroundStyle(EbbTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
