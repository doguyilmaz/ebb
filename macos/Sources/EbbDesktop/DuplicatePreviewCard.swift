import EbbCore
import EbbRuntime
import SwiftUI

struct DuplicatePreviewCard: View {
    let request: DuplicatePreviewRequest
    let kept: Bool
    let previewHeight: CGFloat
    let pdfPages: DuplicatePDFPageLink?
    let linkedPeer: DuplicatePreviewRequest?
    let linkedPageStatus: DuplicatePDFPageLink.Status
    let viewportLink: DuplicateImageViewportLink?
    @StateObject private var preview: DuplicatePreviewState
    init(request: DuplicatePreviewRequest, kept: Bool, previewHeight: CGFloat, cache: DuplicatePreviewCache,
         pdfPages: DuplicatePDFPageLink? = nil, linkedPeer: DuplicatePreviewRequest? = nil,
         linkedPageStatus: DuplicatePDFPageLink.Status = .idle,
         viewportLink: DuplicateImageViewportLink? = nil, fileChanged: @escaping @MainActor () -> Void = {}) {
        self.request = request
        self.kept = kept
        self.previewHeight = previewHeight
        self.pdfPages = pdfPages
        self.linkedPeer = linkedPeer
        self.linkedPageStatus = linkedPageStatus
        self.viewportLink = viewportLink
        _preview = StateObject(wrappedValue: DuplicatePreviewState(cache: cache, request: request, fileChanged: fileChanged))
    }
    static func offersPreview(_ copy: DuplicateCopy) -> Bool {
        copy.stamp != nil && DuplicatePreviewRequest.supports(path: copy.path)
    }
    var body: some View {
        previewSurface
            .onAppear { pdfPages?.attach(preview, for: request) }
            .onDisappear {
                pdfPages?.detach(preview, for: request)
                preview.cancel()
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
                    Button("Load preview") {
                        let page = linkedPeer.flatMap { pdfPages?.page(for: $0) } ?? request.page
                        preview.start(request.selectingPage(page))
                    }.buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
                }
            case .loading: ProgressView("Reading preview…").font(.system(size: 12))
            case let .ready(image, detail):
                VStack(spacing: 4) {
                    DuplicatePreviewCanvas(image: image, role: kept ? "Kept copy" : "Comparison copy",
                                           contentID: preview.contentID, inspect: {
                                               if !linkedPageStatus.isReading { preview.improveDetail() }
                                           },
                                           viewportLink: viewportLink, viewportRequest: viewportLink == nil ? nil : request,
                                           bookmark: preview.inspectionBookmark)
                        .overlay(alignment: .topTrailing) {
                            if case .reading(let page) = linkedPageStatus {
                                ProgressView().controlSize(.small).padding(5)
                                    .background(EbbTheme.paper, in: RoundedRectangle(cornerRadius: 5))
                                    .accessibilityLabel("Reading page \(page) in both copies")
                                    .help("Still showing page \(preview.pageNumber). Reading page \(page) in both copies.")
                            } else if preview.isLoading {
                                ProgressView().controlSize(.small).padding(5)
                                    .background(EbbTheme.paper, in: RoundedRectangle(cornerRadius: 5))
                                    .accessibilityLabel(preview.isLoadingDetail ? "Reading more detail" : "Reading PDF page")
                            } else if case let .failed(page, initiator, message, canRetry) = linkedPageStatus, initiator == request {
                                pageReadNotice(page, message: message, retry: canRetry ? { changePage(page) } : nil)
                            } else if let page = preview.failedPage?.page {
                                pageReadNotice(page, message: "Try reading page \(page) again.") {
                                    if linkedPeer == nil { preview.retryPage() }
                                    else { changePage(page) }
                                }
                            } else if let failure = preview.detailFailure {
                                Button { preview.retryDetail() } label: { Image(systemName: "exclamationmark.circle") }
                                    .buttonStyle(.borderless).foregroundStyle(EbbTheme.warning).padding(5)
                                    .background(EbbTheme.paper, in: RoundedRectangle(cornerRadius: 5))
                                    .help(failure + " Click to retry more detail.")
                                    .accessibilityLabel("Retry detailed preview · " + (kept ? "Kept copy" : "Comparison copy"))
                            }
                        }
                    if (preview.pageCount ?? 0) > 1 {
                        DuplicatePreviewPageControls(preview: preview, role: kept ? "Kept copy" : "Comparison copy",
                                                     linkedRead: linkedPageStatus.isReading, changePage: changePage)
                    }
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

    private func changePage(_ page: Int) {
        if let pdfPages, let linkedPeer { pdfPages.turn(from: request, to: linkedPeer, page: page) }
        else { preview.showPage(page, for: request) }
    }

    private func pageReadNotice(_ page: Int, message: String, retry: (() -> Void)?) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.circle").foregroundStyle(EbbTheme.warning).accessibilityHidden(true)
            Text("Page \(page) unavailable").lineLimit(1)
            if let retry {
                Button("Retry", action: retry).buttonStyle(.borderless).foregroundStyle(EbbTheme.tide)
                    .accessibilityLabel("Retry PDF page \(page) · " + (kept ? "Kept copy" : "Comparison copy"))
            }
        }
        .font(EbbTheme.caption).foregroundStyle(EbbTheme.ink)
        .padding(.horizontal, 7).padding(.vertical, 4)
        .background(EbbTheme.paper, in: RoundedRectangle(cornerRadius: 5))
        .help("Still showing page \(preview.pageNumber). " + message)
    }
}
