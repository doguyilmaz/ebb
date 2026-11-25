import EbbCore
import EbbRuntime
import SwiftUI

struct DuplicatePreviewCard: View {
    let copy: DuplicateCopy
    let size: UInt64
    let resultTime: String
    let kept: Bool
    let reveal: (String) -> Void
    let root: String?
    let keep: (() -> Void)?
    var previewHeight: CGFloat = 100
    @StateObject private var preview: DuplicatePreviewState
    init(copy: DuplicateCopy, size: UInt64, resultTime: String, kept: Bool, reveal: @escaping (String) -> Void, previewHeight: CGFloat = 100, cache: DuplicatePreviewCache, root: String? = nil, keep: (() -> Void)? = nil) {
        self.root = root; self.keep = keep
        self.copy = copy; self.size = size; self.resultTime = resultTime; self.kept = kept; self.reveal = reveal; self.previewHeight = previewHeight
        let request = DuplicatePreviewRequest(path: copy.path, logicalBytes: size, modified: copy.mtime, resultTime: resultTime, stamp: copy.stamp)
        _preview = StateObject(wrappedValue: DuplicatePreviewState(cache: cache, request: request))
    }
    private var request: DuplicatePreviewRequest { .init(path: copy.path, logicalBytes: size, modified: copy.mtime, resultTime: resultTime, stamp: copy.stamp) }
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: kept ? "checkmark.circle.fill" : "doc.on.doc").frame(width: 14, height: 16, alignment: .leading).accessibilityHidden(true)
                        .foregroundStyle(kept ? EbbTheme.tide : EbbTheme.secondary)
                    Text(kept ? "Kept copy" : "Compare with")
                }
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(EbbTheme.ink)
                    .accessibilityElement(children: .combine)
                Spacer(minLength: 8)
                if !kept, let keep {
                    Button("Keep this", action: keep).buttonStyle(.borderless)
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(EbbTheme.tide)
                        .help("Keep this copy instead. Nothing is removed until you review and confirm.")
                        .accessibilityLabel("Keep previewed copy: \(copy.path)")
                }
                Button { reveal(copy.path) } label: { Image(systemName: "arrow.up.forward.square") }
                    .buttonStyle(.borderless).help("Show in Finder").accessibilityLabel("Show \(URL(fileURLWithPath: copy.path).lastPathComponent) in Finder")
            }.frame(height: 20)
            if request.supported, request.stamp != nil {
                previewSurface
                caption
            } else {
                fileIdentity
            }
        }.frame(minWidth: 0, maxWidth: .infinity, alignment: .topLeading).onDisappear { preview.cancel() }
    }

    private var caption: some View {
        DuplicatePreviewCaption(copy: copy, root: root, kept: kept).frame(height: 38)
    }

    private var fileIdentity: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: DuplicateFileCategory.category(path: copy.path).symbol)
                .font(.system(size: 21, weight: .regular))
                .foregroundStyle(kept ? EbbTheme.tide : EbbTheme.secondary)
                .frame(width: 36, height: 38)
                .accessibilityHidden(true)
            DuplicatePreviewCaption(copy: copy, root: root, kept: kept, stacked: true).frame(height: 58)
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity)
        .frame(height: previewHeight + 47)
        .background(EbbTheme.paper, in: RoundedRectangle(cornerRadius: 10))
        .overlay(alignment: .leading) {
            Capsule().fill(kept ? EbbTheme.tide : EbbTheme.line)
                .frame(width: 3).padding(.vertical, 16).accessibilityHidden(true)
        }
    }

    private var previewSurface: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10).fill(EbbTheme.paper)
            switch preview.phase {
            case .idle:
                VStack(spacing: previewHeight < 96 ? 6 : 10) {
                    Image(systemName: request.isPDF ? "doc.richtext" : "photo.on.rectangle")
                        .font(.system(size: previewHeight < 96 ? 22 : 27, weight: .light)).foregroundStyle(EbbTheme.muted)
                        .accessibilityHidden(true)
                    Button("Load preview") { preview.start(request) }.buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
                }
            case .loading: ProgressView("Reading preview…").font(.system(size: 12))
            case let .ready(image, detail):
                VStack(spacing: 4) {
                    DuplicatePreviewCanvas(image: image, role: kept ? "Kept copy" : "Comparison copy",
                                           contentID: preview.contentID, inspect: { preview.improveDetail() })
                        .overlay(alignment: .topTrailing) {
                            if preview.isLoading {
                                ProgressView().controlSize(.small).padding(5)
                                    .background(EbbTheme.paper, in: RoundedRectangle(cornerRadius: 5))
                                    .accessibilityLabel(preview.isLoadingDetail ? "Reading more detail" : "Reading PDF page")
                            } else if let page = preview.failedPage?.page {
                                pageReadNotice(page)
                            } else if let failure = preview.detailFailure {
                                Button { preview.retryDetail() } label: { Image(systemName: "exclamationmark.circle") }
                                    .buttonStyle(.borderless).foregroundStyle(EbbTheme.warning).padding(5)
                                    .background(EbbTheme.paper, in: RoundedRectangle(cornerRadius: 5))
                                    .help(failure + " Click to retry more detail.")
                                    .accessibilityLabel("Retry detailed preview · " + (kept ? "Kept copy" : "Comparison copy"))
                            }
                        }
                    if (preview.pageCount ?? 0) > 1 { DuplicatePreviewPageControls(preview: preview, request: request, role: kept ? "Kept copy" : "Comparison copy") }
                    else { Text(detail).font(.system(size: 11)).foregroundStyle(EbbTheme.secondary).frame(height: 24) }
                }.padding(8)
            case let .failed(message, retry):
                VStack(spacing: 4) {
                    Text(message).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).multilineTextAlignment(.center)
                    if retry != nil {
                        Button("Retry preview") { preview.retryPreview() }.buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
                    }
                }.padding(8)
            }
        }.frame(height: previewHeight)
    }

    private func pageReadNotice(_ page: Int) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.circle").foregroundStyle(EbbTheme.warning).accessibilityHidden(true)
            Text("Page \(page) unavailable").lineLimit(1)
            Button("Retry") { preview.retryPage() }.buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
                .accessibilityLabel("Retry PDF page \(page) · " + (kept ? "Kept copy" : "Comparison copy"))
        }
        .font(EbbTheme.caption).foregroundStyle(EbbTheme.ink)
        .padding(.horizontal, 7).padding(.vertical, 4)
        .background(EbbTheme.paper, in: RoundedRectangle(cornerRadius: 5))
        .help("Still showing page \(preview.pageNumber). Try reading page \(page) again.")
    }
}
