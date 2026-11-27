import EbbRuntime
import SwiftUI

struct ImageSearchPreviewCard: View {
    let request: DuplicatePreviewRequest
    let role: String
    let folder: String
    let reveal: (String) -> Void
    let showLocation: () -> Void
    let viewportLink: DuplicateImageViewportLink?
    let pdfFrame: PDFComparisonPreviewFrame?
    let pdfLoading: Bool
    let canInspectPDF: Bool
    @StateObject private var preview: DuplicatePreviewState
    init(request: DuplicatePreviewRequest, role: String, folder: String, cache: DuplicatePreviewCache, owner: ImageSearch,
         resultID: String, reveal: @escaping (String) -> Void, showLocation: @escaping () -> Void,
         viewportLink: DuplicateImageViewportLink? = nil, pdfFrame: PDFComparisonPreviewFrame? = nil,
         pdfLoading: Bool = false, canInspectPDF: Bool = false,
         invalidatePDF: (@MainActor (DuplicatePreviewRequest, String) -> Void)? = nil) {
        self.request = request; self.role = role; self.folder = folder; self.reveal = reveal
        self.showLocation = showLocation
        self.viewportLink = viewportLink
        self.pdfFrame = pdfFrame; self.pdfLoading = pdfLoading; self.canInspectPDF = canInspectPDF
        _preview = StateObject(wrappedValue: DuplicatePreviewState(load: { [weak owner] request in
            guard let owner else { throw CancellationError() }
            do { return try await owner.loadPreview(request, resultID: resultID) }
            catch {
                if !Task.isCancelled, let error = error as? DuplicatePreviewError, error == .changed || error == .unverified {
                    await invalidatePDF?(request, error.localizedDescription)
                }
                throw error
            }
        }, cache: request.isPDF ? nil : cache, request: request))
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(role).font(.system(size: 14, weight: .semibold)).foregroundStyle(role == "Reference" ? EbbTheme.tide : EbbTheme.ink)
                Spacer(minLength: 4)
                Button("Location", action: showLocation)
                    .font(EbbTheme.caption).buttonStyle(.borderless).foregroundStyle(EbbTheme.secondary)
                    .help("Show the full recorded path")
                    .accessibilityLabel("Show recorded location of \(role.lowercased()) file")
                Button { reveal(request.path) } label: { Image(systemName: "arrow.up.forward.square") }
                    .buttonStyle(.borderless).help("Show in Finder").accessibilityLabel("Show \(role.lowercased()) file in Finder")
            }.frame(height: 24)
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(EbbTheme.paper)
                if request.isPDF {
                    if let pdfFrame {
                        let image = pdfImage(for: pdfFrame)
                        DuplicatePreviewCanvas(image: image, role: role, contentID: pdfFrame.id,
                            inspect: canInspectPDF ? { preview.improveDetail() } : nil).padding(8)
                    } else if pdfLoading {
                        ProgressView().controlSize(.small).accessibilityLabel("Reading \(role.lowercased()) PDF preview")
                    } else {
                        Image(systemName: "doc").font(.system(size: 24)).foregroundStyle(EbbTheme.muted)
                    }
                } else {
                    switch preview.phase {
                    case .idle, .loading: ProgressView().controlSize(.small).accessibilityLabel("Reading \(role.lowercased()) preview")
                    case .ready(let image, _):
                        DuplicatePreviewCanvas(image: image, role: role, contentID: preview.contentID, inspect: { preview.improveDetail() },
                            viewportLink: viewportLink, viewportRequest: viewportLink == nil ? nil : request).padding(8)
                    case let .failed(message, retry):
                        VStack(spacing: 10) {
                            Image(systemName: "photo.badge.exclamationmark").font(.system(size: 26))
                            Text(message).font(.system(size: 13)).multilineTextAlignment(.center)
                            if retry != nil {
                                Button("Try preview again") { preview.retryPreview() }.buttonStyle(.borderless)
                            }
                        }.foregroundStyle(EbbTheme.secondary).padding(18)
                    }
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .topTrailing) {
                    if preview.isLoadingDetail { ProgressView().controlSize(.small).padding(10) }
                    else if let failure = preview.detailFailure, !request.isPDF || canInspectPDF {
                        Button { preview.retryDetail() } label: { Image(systemName: "exclamationmark.circle") }.buttonStyle(.borderless).padding(10).help(failure)
                    }
                }
            VStack(alignment: .leading, spacing: 5) {
                Text(URL(fileURLWithPath: request.path).lastPathComponent).font(.system(size: 14, weight: .medium)).lineLimit(1).truncationMode(.middle)
                Text(folder).font(.system(size: 12)).foregroundStyle(EbbTheme.secondary).lineLimit(1).truncationMode(.middle)
                    .accessibilityLabel((request.path as NSString).deletingLastPathComponent)
                HStack {
                    Text(DiskFormat.bytes(request.logicalBytes)).monospacedDigit()
                    Spacer(minLength: 8)
                    Text(DiskFormat.fileDate(request.modified)).lineLimit(1)
                }.font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
            }.frame(height: 64, alignment: .topLeading).help(request.path)
                .accessibilityElement(children: .contain).accessibilityLabel(role + " file details")
        }.frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
            .onAppear {
                if request.isPDF { preview.acceptVerifiedPDFFrame(pdfFrame) }
                else { preview.start(request) }
            }
            .onChange(of: request) { if !$0.isPDF { preview.start($0) } }
            .onChange(of: pdfFrame?.id) { _ in preview.acceptVerifiedPDFFrame(pdfFrame) }
            .onDisappear { preview.cancel() }
    }

    private func pdfImage(for frame: PDFComparisonPreviewFrame) -> NSImage {
        if preview.pageNumber == frame.request.page, case .ready(let image, _) = preview.phase { return image }
        return frame.image
    }
}
