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
                    VStack(alignment: .leading, spacing: 5) {
                        Text(finding.title).font(.system(size: 15, weight: .medium)).foregroundStyle(EbbTheme.ink)
                            .lineLimit(2).truncationMode(.middle).fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 8) {
                            Text(finding.cleanupActionTitle)
                                .foregroundStyle(finding.canReview && FindingRemovalPresentation(finding: finding).permanent ? EbbTheme.warning : EbbTheme.secondary)
                                .fixedSize(horizontal: true, vertical: false)
                            if finding.canReview {
                                Text(finding.cleanupSafetyTitle).foregroundStyle(finding.safetyColor)
                            }
                            if !finding.targets.isEmpty {
                                Text("\(finding.targets.count.formatted()) \(finding.targets.count == 1 ? "location" : "locations")")
                                    .foregroundStyle(EbbTheme.muted)
                            }
                        }.font(.system(size: 13)).lineLimit(1)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    Text(DiskFormat.bytes(finding.bytes)).font(.system(size: 14, weight: .medium))
                        .foregroundStyle(EbbTheme.ink).monospacedDigit().frame(width: 78, alignment: .trailing)
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .medium)).foregroundStyle(EbbTheme.muted)
                }.padding(.vertical, 12).frame(minHeight: 54).contentShape(Rectangle())
            }.buttonStyle(.plain).help("Inspect \(finding.title)")
                .background(hovered ? EbbTheme.raised.opacity(0.65) : Color.clear)
                .onHover { hovered = $0 }
            WorkspaceDivider()
        }
    }
}
