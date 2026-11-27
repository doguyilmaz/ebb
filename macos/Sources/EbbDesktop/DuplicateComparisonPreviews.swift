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
    var fileChanged: @MainActor () -> Void = {}
    @StateObject private var pages = DuplicatePDFPageLink()
    @StateObject private var inspection = DuplicateImageViewportLink()
    @State private var linked: Set<DuplicatePreviewRequest> = []

    var body: some View {
        let keptRequest = request(for: keeper)
        let comparedRequest = request(for: compared)
        let pair = Set([keptRequest, comparedRequest].compactMap { $0 })
        let showsPDFLink = pair.count == 2 && pair.allSatisfy(\.isPDF)
        let showsPhotoLink = pair.count == 2 && pair.allSatisfy { !$0.isPDF }
        let isLinked = (showsPDFLink || showsPhotoLink) && linked == pair
        HStack(alignment: .top, spacing: 41) {
            ForEach([keeper, compared]) { copy in
                let kept = copy.path == keeper.path
                if let request = kept ? keptRequest : comparedRequest {
                    DuplicatePreviewCard(request: request, kept: kept, previewHeight: height, cache: cache,
                        pdfPages: request.isPDF ? pages : nil,
                        linkedPeer: isLinked && showsPDFLink ? (kept ? comparedRequest : keptRequest) : nil,
                        linkedPageStatus: isLinked && showsPDFLink ? pages.status : .idle,
                        viewportLink: showsPhotoLink ? inspection : nil,
                        fileChanged: {
                            linked = []
                            inspection.unlink()
                            fileChanged()
                        })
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
            if showsPDFLink || showsPhotoLink, let keptRequest, let comparedRequest {
                ComparisonLinkButton(linked: isLinked, pdfPages: showsPDFLink) {
                    if isLinked {
                        linked = []
                        pages.cancel()
                        inspection.unlink()
                    } else {
                        linked = pair
                        if showsPDFLink { pages.align(keeping: keptRequest, compared: comparedRequest) }
                        else { inspection.link(keeping: keptRequest, compared: comparedRequest) }
                    }
                }.padding(.bottom, 8)
            }
        }
        .onChange(of: pair) { updated in
            if updated != linked && !linked.isEmpty {
                linked = []
                pages.cancel()
                inspection.unlink()
            }
        }
        .onChange(of: pages.status) { status in
            if status == .copyChanged { linked = [] }
        }
    }

    private func request(for copy: DuplicateCopy) -> DuplicatePreviewRequest? {
        guard DuplicatePreviewCard.offersPreview(copy) else { return nil }
        return DuplicatePreviewRequest(path: copy.path, logicalBytes: bytes, modified: copy.mtime,
            resultTime: resultTime, stamp: copy.stamp)
    }
}
