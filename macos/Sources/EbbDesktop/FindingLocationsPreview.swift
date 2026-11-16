import EbbCore
import SwiftUI

/// Bounded, scan-recorded context. No filesystem reads or sorting on selection.
struct FindingLocationsPreview: View {
    let targets: [Target]
    let reveal: (String) -> Void
    let showAll: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(targets.count == 1 ? "Recorded location" : "Recorded locations")
                    .font(.system(size: 15, weight: .semibold))
                Spacer(minLength: 12)
                Button(targets.count > 2 ? "View all \(targets.count.formatted())" : "Open list", action: showAll)
                    .buttonStyle(.borderless).font(.system(size: 13))
                    .accessibilityLabel("Show all \(targets.count.formatted()) recorded \(targets.count == 1 ? "location" : "locations")")
            }
            ForEach(Array(targets.prefix(2).enumerated()), id: \.offset) { index, target in
                if index > 0 { Divider() }
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(target.cleanupLocationName).font(.system(size: 14, weight: .medium))
                            .lineLimit(1).truncationMode(.middle).help(target.path)
                        Text(target.path).font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
                            .lineLimit(1).truncationMode(.middle).textSelection(.enabled).help(target.path)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    Text(DiskFormat.bytes(target.bytes)).font(.system(size: 13, weight: .medium))
                        .monospacedDigit().foregroundStyle(EbbTheme.secondary).fixedSize()
                    Button { reveal(target.path) } label: { Image(systemName: "arrow.up.forward.square") }
                        .buttonStyle(.borderless).disabled(!(target.path as NSString).isAbsolutePath)
                        .accessibilityLabel("Show \(target.cleanupLocationName) in Finder").help("Show in Finder")
                }.frame(minHeight: 48).accessibilityElement(children: .contain)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
