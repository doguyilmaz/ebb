import EbbCore
import SwiftUI

struct CleanupCategoryRow: View {
    let finding: FindingView
    let inspect: () -> Void
    @State private var hovered = false

    var body: some View {
        VStack(spacing: 0) {
            Button(action: inspect) {
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 10) {
                            Text(finding.title).font(.system(size: 15, weight: .medium)).foregroundStyle(EbbTheme.ink)
                                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                            EbbBadge(text: finding.safety).fixedSize()
                        }
                        Text(finding.why).font(.system(size: 14)).foregroundStyle(EbbTheme.muted).lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if finding.ignored { Text("Ignored").font(.system(size: 12)).foregroundStyle(EbbTheme.muted) }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    Text(DiskFormat.bytes(finding.bytes)).font(.system(size: 14, weight: .medium))
                        .foregroundStyle(EbbTheme.ink).monospacedDigit().frame(width: 78, alignment: .trailing)
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .medium)).foregroundStyle(EbbTheme.muted)
                }.padding(.vertical, 16).contentShape(Rectangle())
            }.buttonStyle(.plain).help("Inspect \(finding.title)")
                .background(hovered ? EbbTheme.raised.opacity(0.65) : Color.clear)
                .onHover { hovered = $0 }
            Divider()
        }
    }
}
