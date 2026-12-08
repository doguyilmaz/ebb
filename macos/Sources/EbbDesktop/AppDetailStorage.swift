import SwiftUI

struct AppDetailStorage: View {
    var appLabel = "Application"
    let app: String
    let data: String

    var body: some View {
        HStack(spacing: 13) {
            metric(appLabel, value: app, tint: EbbTheme.tide)
            metric("Related files", value: data, tint: EbbTheme.palette[2])
        }
        .help("Measured sizes before selection. Related files include kept locations when measured. ≥ means at least this much was measured.")
    }

    private func metric(_ label: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
            Text(value).font(.system(size: 18, weight: .medium)).monospacedDigit()
        }
        .fixedSize(horizontal: true, vertical: false)
        .frame(minWidth: 83, alignment: .leading)
        .padding(.leading, 9)
        .overlay(alignment: .leading) {
            Capsule().fill(tint).frame(width: 2).padding(.vertical, 2).accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }
}
