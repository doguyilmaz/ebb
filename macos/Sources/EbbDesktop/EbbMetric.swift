import SwiftUI

struct EbbMetric: View {
    let title: String
    let value: String
    let detail: String
    var accent = false

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            EbbLabel(text: title)
            Text(value).font(EbbTheme.display.monospacedDigit()).foregroundStyle(accent ? EbbTheme.orange : EbbTheme.ink)
                .lineLimit(1).minimumScaleFactor(0.65)
            Text(detail).font(EbbTheme.caption).foregroundStyle(EbbTheme.muted)
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
