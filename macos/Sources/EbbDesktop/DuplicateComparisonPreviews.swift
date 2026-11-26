import EbbCore
import EbbRuntime
import SwiftUI

struct DuplicateComparisonPreviews: View {
    let keeper: DuplicateCopy
    let compared: DuplicateCopy
    let bytes: UInt64
    let resultTime: String
    let width: CGFloat
    let height: CGFloat
    let cache: DuplicatePreviewCache
    @StateObject private var pages = DuplicatePDFPageLink()
    @State private var linked: Set<DuplicatePreviewRequest> = []

    var body: some View {
        let keptRequest = request(for: keeper)
        let comparedRequest = request(for: compared)
        let pdfs = [keptRequest, comparedRequest].compactMap { $0 }.filter(\.isPDF)
        let pair = Set(pdfs)
        let isLinked = pair.count == 2 && linked == pair
        HStack(alignment: .top, spacing: 41) {
            ForEach([keeper, compared]) { copy in
                let kept = copy.path == keeper.path
                if let request = kept ? keptRequest : comparedRequest {
                    DuplicatePreviewCard(request: request, kept: kept, previewHeight: height, cache: cache,
                        pdfPages: request.isPDF ? pages : nil,
                        linkedPeer: isLinked ? (kept ? comparedRequest : keptRequest) : nil)
                        .frame(width: width).id(request)
                } else {
                    Text(DuplicatePreviewRequest.supports(path: copy.path)
                        ? "Search again to verify this copy" : "No preview for this file type")
                        .font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                        .multilineTextAlignment(.center).padding(.horizontal, 8)
                        .frame(width: width, height: height)
                }
            }
        }
        .overlay(alignment: .bottom) {
            if pair.count == 2, let keptRequest, let comparedRequest {
                Button {
                    if isLinked { linked = [] }
                    else {
                        linked = pair
                        pages.align(keeping: keptRequest, compared: comparedRequest)
                    }
                } label: {
                    Image(systemName: isLinked ? "link.circle.fill" : "link")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(isLinked ? EbbTheme.tide : EbbTheme.secondary)
                        .frame(width: 26, height: 24)
                        .background(isLinked ? EbbTheme.selected : Color.clear, in: RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                }.buttonStyle(.borderless)
                    .accessibilityLabel("Link PDF pages")
                    .accessibilityValue(isLinked ? "On" : "Off")
                    .accessibilityIdentifier("duplicates.link-pdf-pages")
                    .help(isLinked ? "Unlink PDF pages to inspect them independently" : "Link PDF pages to turn them together")
                    .padding(.bottom, 8)
            }
        }
        .onChange(of: pair) { updated in
            if updated != linked && !linked.isEmpty { linked = [] }
        }
    }

    private func request(for copy: DuplicateCopy) -> DuplicatePreviewRequest? {
        guard DuplicatePreviewCard.offersPreview(copy) else { return nil }
        return DuplicatePreviewRequest(path: copy.path, logicalBytes: bytes, modified: copy.mtime,
            resultTime: resultTime, stamp: copy.stamp)
    }
}
