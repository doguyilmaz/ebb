import SwiftUI

struct EbbMetric: View {
    let title: String
    let value: String
    let detail: String
    var accent = false

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            EbbLabel(text: title)
            Text(value).font(EbbTheme.number(36)).foregroundStyle(accent ? EbbTheme.orange : EbbTheme.ink)
                .lineLimit(1).minimumScaleFactor(0.65)
            Text(detail).font(EbbTheme.body(11)).foregroundStyle(EbbTheme.muted)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
