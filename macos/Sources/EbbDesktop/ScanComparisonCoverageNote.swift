import SwiftUI

struct ScanComparisonCoverageNote: View {
    let title: String

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(EbbTheme.caption.weight(.semibold)).foregroundStyle(EbbTheme.ink)
                Text(ScanComparisonCoverage.explanation).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
            }.lineLimit(1)
        } icon: {
            Image(systemName: "exclamationmark.circle").foregroundStyle(EbbTheme.orange)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}
