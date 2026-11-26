import EbbCore
import SwiftUI

/// Bounded, scan-recorded context. No filesystem reads or sorting on selection.
struct FindingLocationsPreview: View {
    let targets: [Target]
    let reveal: ((String) -> Void)?
    let showAll: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(targets.count == 1 ? "Recorded location" : "Recorded locations")
                    .font(EbbTheme.heading)
                Spacer(minLength: 12)
                Button(targets.count > 2 ? "View all \(targets.count.formatted())" : "Open list", action: showAll)
                    .buttonStyle(.borderless).font(.system(size: 13))
                    .accessibilityLabel("Show all \(targets.count.formatted()) recorded \(targets.count == 1 ? "location" : "locations")")
            }
            ForEach(Array(targets.prefix(2).enumerated()), id: \.offset) { index, target in
                if index > 0 { WorkspaceDivider() }
                HStack(spacing: 12) {
                    Text(target.cleanupLocationName).font(.system(size: 14, weight: .medium))
                        .lineLimit(1).truncationMode(.middle).help(target.path)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let protection = target.cleanupProtection {
                        Image(systemName: CleanupProtection.symbol).foregroundStyle(EbbTheme.secondary)
                            .help(protection.title + "\n" + protection.explanation).accessibilityLabel(protection.title)
                    }
                    Text(DiskFormat.bytes(target.bytes)).font(.system(size: 13, weight: .medium))
                        .monospacedDigit().foregroundStyle(EbbTheme.secondary).fixedSize()
                    Button { reveal?(target.path) } label: { Image(systemName: "arrow.up.forward.square") }
                        .buttonStyle(.borderless).disabled(reveal == nil || !(target.path as NSString).isAbsolutePath)
                        .accessibilityLabel("Show \(target.cleanupLocationName) in Finder").help("Show in Finder")
                }.frame(minHeight: 32).accessibilityElement(children: .contain)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
