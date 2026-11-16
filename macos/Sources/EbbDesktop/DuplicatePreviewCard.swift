import EbbCore
import EbbRuntime
import SwiftUI

struct DuplicatePreviewCard: View {
    let copy: DuplicateCopy
    let size: UInt64
    let resultTime: String
    let kept: Bool
    let reveal: (String) -> Void
    var previewHeight: CGFloat = 100
    @StateObject private var preview: DuplicatePreviewState
    init(copy: DuplicateCopy, size: UInt64, resultTime: String, kept: Bool, reveal: @escaping (String) -> Void, previewHeight: CGFloat = 100, cache: DuplicatePreviewCache) {
        self.copy = copy; self.size = size; self.resultTime = resultTime; self.kept = kept; self.reveal = reveal; self.previewHeight = previewHeight
        let request = DuplicatePreviewRequest(path: copy.path, logicalBytes: size, modified: copy.mtime, resultTime: resultTime, stamp: copy.stamp)
        _preview = StateObject(wrappedValue: DuplicatePreviewState(cache: cache, request: request))
    }
    private var request: DuplicatePreviewRequest { .init(path: copy.path, logicalBytes: size, modified: copy.mtime, resultTime: resultTime, stamp: copy.stamp) }
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Label(kept ? "Kept copy" : "Compare with", systemImage: kept ? "checkmark.circle.fill" : "doc.on.doc")
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(kept ? EbbTheme.tide : EbbTheme.secondary)
                Spacer()
                Button { reveal(copy.path) } label: { Image(systemName: "arrow.up.forward.square") }
                    .buttonStyle(.borderless).help("Show in Finder").accessibilityLabel("Show \(URL(fileURLWithPath: copy.path).lastPathComponent) in Finder")
            }.frame(height: 20)
            ZStack {
                RoundedRectangle(cornerRadius: 10).fill(EbbTheme.paper)
                switch preview.phase {
                case .idle:
                    VStack(spacing: 10) {
                        Image(systemName: request.supported ? "photo.on.rectangle" : "doc.text").font(.system(size: 27, weight: .light)).foregroundStyle(EbbTheme.muted)
                        if request.supported, request.stamp != nil { Button("Load preview") { preview.start(request) }.buttonStyle(.borderless).foregroundStyle(EbbTheme.tide) }
                        else if request.supported { Text("Search again for previews").font(.system(size: 12)).foregroundStyle(EbbTheme.secondary) }
                        else { Text("File comparison").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary) }
                    }
                case .loading: ProgressView("Reading preview…").font(.system(size: 12))
                case let .ready(image, detail):
                    VStack(spacing: 4) {
                        Image(nsImage: image).resizable().scaledToFit()
                            .overlay(alignment: .topTrailing) {
                                if preview.isLoading { ProgressView().controlSize(.small).padding(5).background(EbbTheme.paper, in: RoundedRectangle(cornerRadius: 5)).accessibilityLabel("Reading PDF page") }
                            }
                        if (preview.pageCount ?? 0) > 1 { DuplicatePreviewPageControls(preview: preview, request: request, role: kept ? "Kept copy" : "Comparison copy") }
                        else { Text(detail).font(.system(size: 11)).foregroundStyle(EbbTheme.secondary).frame(height: 24) }
                    }.padding(8)
                case let .failed(message): Text(message).font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).multilineTextAlignment(.center).padding(14)
                }
            }.frame(height: previewHeight)
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(URL(fileURLWithPath: copy.path).lastPathComponent)
                        .font(.system(size: 14, weight: .medium))
                    Text(URL(fileURLWithPath: copy.path).deletingLastPathComponent().path)
                        .font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
                }.lineLimit(1).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading).help(copy.path)
                VStack(alignment: .trailing, spacing: 5) {
                    Text("\(DiskFormat.bytes(copy.bytes)) on disk").monospacedDigit()
                    Text(DiskFormat.fileDate(copy.mtime))
                }.font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).fixedSize()
            }.frame(height: 38, alignment: .top)
        }.frame(minWidth: 0, maxWidth: .infinity, alignment: .topLeading).onDisappear { preview.cancel() }
    }
}
