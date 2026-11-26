import SwiftUI

struct ComparisonLinkButton: View {
    let linked: Bool
    var pdfPages = false
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            Image(systemName: linked ? "link.circle.fill" : "link")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(linked ? EbbTheme.tide : EbbTheme.secondary)
                .frame(width: 26, height: 24)
                .background(linked ? EbbTheme.selected : Color.clear, in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }.buttonStyle(.borderless)
            .accessibilityLabel(pdfPages ? "Link PDF pages" : "Link photo inspection")
            .accessibilityValue(linked ? "On" : "Off")
            .accessibilityIdentifier(pdfPages ? "duplicates.link-pdf-pages" : "duplicates.link-photo-inspection")
            .help(pdfPages
                  ? (linked ? "Unlink PDF pages to inspect them independently" : "Link PDF pages to turn them together")
                  : (linked ? "Unlink zoom and pan" : "Link zoom and pan in both previews"))
    }
}
