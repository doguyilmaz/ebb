import EbbCore
import SwiftUI

struct StoragePickerDetail: View {
    let source: StoragePickerSource?
    var availability: StoragePickerAvailability = .listed

    private var cleanupProtectionReason: String? {
        availability == .listed ? source?.cleanupProtectionReason : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let source {
                VStack(alignment: .leading, spacing: 5) {
                    if availability == .missing {
                        Text("Previously selected").font(EbbTheme.caption.weight(.medium))
                            .foregroundStyle(EbbTheme.secondary)
                    }
                    Text(source.name).font(EbbTheme.title).lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true).help(source.name)
                        .accessibilityAddTraits(.isHeader)
                    Text(source.path).font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
                        .lineLimit(2).truncationMode(.middle).textSelection(.enabled).help(source.path)
                }
                Text(availability.title ?? source.detailSummary).font(.system(size: 13, weight: .medium))
                    .foregroundStyle(availability == .listed && source.canScan ? EbbTheme.tide : EbbTheme.orange)
                    .lineLimit(1)
                    .frame(height: 20, alignment: .leading)
                Text(source.explanation(for: availability))
                    .font(.system(size: 14)).foregroundStyle(EbbTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if let cleanupProtectionReason {
                    Divider()
                    HStack(alignment: .top, spacing: 9) {
                        Image(systemName: CleanupProtection.symbol)
                            .font(.system(size: 13)).foregroundStyle(EbbTheme.tide)
                            .frame(width: 16, height: 20).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Cleanup keeps files here").font(.system(size: 13, weight: .semibold))
                            Text(cleanupProtectionReason).font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                Spacer(minLength: 0)
                if let provenance = source.provenance {
                    Text(provenance).font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).lineLimit(3)
                } else if availability == .listed && source.canScan && cleanupProtectionReason == nil {
                    Text("Review cleanup suggestions separately after the scan.")
                        .font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).lineLimit(3)
                }
            } else {
                Image(systemName: "externaldrive.badge.magnifyingglass").font(.system(size: 34, weight: .light)).foregroundStyle(EbbTheme.tide)
                    .padding(.top, 30)
                Text("Where should we look?").font(EbbTheme.title)
                Text("Choose a disk or folder to see its details. For another location, use Choose folder.")
                    .font(.system(size: 14)).foregroundStyle(EbbTheme.secondary)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
