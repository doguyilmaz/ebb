import EbbCore
import SwiftUI

/// Bounded, scan-recorded context. No filesystem reads or sorting on selection.
struct FindingLocationsPreview: View {
    let targets: [Target]
    let reveal: ((String) -> Void)?
    let showAll: () -> Void

    var body: some View {
        let folders = distinctFolders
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
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: target.cleanupFilename).font(EbbTheme.body.weight(.medium))
                        if target.path.utf8.first == 0x2F, target.path != "/" {
                            let folder = folders.isEmpty ? (target.path as NSString).deletingLastPathComponent : folders[index]
                            Text(verbatim: folder).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                                .accessibilityLabel(target.path)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                        .lineLimit(1).truncationMode(.middle).help(target.path)
                    VStack(alignment: .trailing, spacing: 3) {
                        Text(DiskFormat.bytes(target.bytes)).font(EbbTheme.caption.weight(.medium))
                            .monospacedDigit().foregroundStyle(EbbTheme.secondary)
                        if let protection = target.cleanupProtection {
                            Label("Kept", systemImage: CleanupProtection.symbol)
                                .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                                .help(protection.explanation).accessibilityLabel(protection.title)
                        }
                    }
                    .fixedSize()
                    Button { reveal?(target.path) } label: { Image(systemName: "arrow.up.forward.square") }
                        .buttonStyle(.borderless).disabled(reveal == nil || !(target.path as NSString).isAbsolutePath)
                        .accessibilityLabel("Show \(target.path) in Finder").help("Show in Finder")
                }.padding(.vertical, 3).frame(minHeight: 40).accessibilityElement(children: .contain)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var distinctFolders: [String] {
        guard targets.count >= 2, targets[0].path.utf8.first == 0x2F, targets[1].path.utf8.first == 0x2F,
              targets[0].cleanupFilename == targets[1].cleanupFilename else { return [] }
        return DistinctFileFolders.labels(for: [targets[0].path, targets[1].path])
    }
}
