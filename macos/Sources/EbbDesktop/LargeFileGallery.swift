import EbbCore
import EbbRuntime
import SwiftUI

struct LargeFileGallery: View {
    let items: [FileItem]
    let allowsLive: Bool
    @Binding var selection: FilePathSet
    let inspect: (FileItem) -> Void
    @State private var reader = GalleryThumbnailReader()

    var body: some View {
        WorkspaceScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 194, maximum: 300), spacing: 16)], spacing: 18) {
                ForEach(items, id: \.galleryKey) { item in
                    LargeFileTile(item: item, reader: reader, allowsLive: allowsLive,
                                  selected: selection.contains(item.path), inspect: { inspect(item) }) { checked in
                        if !checked { selection.remove(item.path) }
                        else if allowsLive && item.cleanupProtection == nil { selection.insert(item.path) }
                    }
                }
            }.padding(20)
        }
    }
}

private extension FileItem {
    var galleryKey: FilePathKey { .init(path: path) }
}

private struct LargeFileTile: View {
    let item: FileItem
    let reader: GalleryThumbnailReader
    let allowsLive: Bool
    let selected: Bool
    let inspect: () -> Void
    let toggle: (Bool) -> Void
    private struct Request: Equatable {
        let item: FileItem
        let allowsLive: Bool
    }
    @State private var preview: (item: FileItem, image: CGImage)?
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: inspect) {
                ZStack {
                    EbbTheme.raised
                    if allowsLive, let preview, preview.item == item {
                        Image(decorative: preview.image, scale: 2).resizable().scaledToFit()
                    } else {
                        Image(systemName: item.onlineOnly ? "icloud" : item.cleanupProtection != nil ? "lock" : "doc")
                            .font(.system(size: 30, weight: .light)).foregroundStyle(EbbTheme.secondary)
                    }
                }
                .frame(height: 142)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(selected ? EbbTheme.tide : hovering ? EbbTheme.tide.opacity(0.65) : EbbTheme.line,
                                      lineWidth: selected ? 2 : 1)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).onHover { inside in EbbMotion.fade(reduceMotion: reduced) { hovering = inside } }
            .accessibilityLabel("Inspect \(item.name)").help(item.path)
            HStack(spacing: 8) {
                Toggle("Select \(item.name) for removal", isOn: Binding(get: { selected }, set: { toggle($0) }))
                    .toggleStyle(.checkbox).labelsHidden()
                    .disabled(!selected && (!allowsLive || item.cleanupProtection != nil))
                    .help(item.cleanupProtection?.explanation ?? "Select for review")
                Text(verbatim: item.name).lineLimit(1).truncationMode(.middle).font(EbbTheme.body.weight(.medium))
                    .help(item.path)
            }
            HStack {
                Text(DiskFormat.bytes(item.alloc)).monospacedDigit()
                Spacer(minLength: 4)
                Text(DiskFormat.fileDate(item.modified))
            }.lineLimit(1).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
        }
        .task(id: Request(item: item, allowsLive: allowsLive)) {
            preview = nil
            guard allowsLive, GalleryThumbnailReader.supports(item) else { return }
            let image = await reader.image(for: item)
            if !Task.isCancelled, let image { preview = (item, image) }
        }
        .onDisappear { preview = nil }
    }
}
