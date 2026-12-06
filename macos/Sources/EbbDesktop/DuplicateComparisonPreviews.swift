import EbbCore
import EbbRuntime
import SwiftUI

struct DuplicateComparisonPreview {
    let request: DuplicatePreviewRequest
    let restriction: DuplicatePreviewError?

    init(_ copy: DuplicateCopy, bytes: UInt64, resultTime: String) {
        request = DuplicatePreviewRequest(path: copy.path, logicalBytes: bytes, modified: copy.mtime,
                                          resultTime: resultTime, stamp: copy.stamp)
        restriction = request.previewRestriction
    }

    var availableRequest: DuplicatePreviewRequest? { restriction == nil ? request : nil }
}

struct DuplicateComparisonPreviews: View {
    let keeper: DuplicateComparisonPreview
    let compared: DuplicateComparisonPreview
    let width: CGFloat
    let height: CGFloat
    let cache: DuplicatePreviewCache
    var fileChanged: @MainActor () -> Void = {}
    @StateObject private var pages = DuplicatePDFPageLink()
    @StateObject private var inspection = DuplicateImageViewportLink()
    @State private var linked: Set<DuplicatePreviewRequest> = []

    var body: some View {
        let keptRequest = keeper.availableRequest
        let comparedRequest = compared.availableRequest
        let pair = Set([keptRequest, comparedRequest].compactMap { $0 })
        let showsPDFLink = pair.count == 2 && pair.allSatisfy(\.isPDF)
        let showsPhotoLink = pair.count == 2 && pair.allSatisfy { !$0.isPDF }
        let isLinked = (showsPDFLink || showsPhotoLink) && linked == pair
        HStack(alignment: .top, spacing: 41) {
            ForEach([keeper, compared], id: \.request) { copy in
                let kept = copy.request == keeper.request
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
                    Text(unavailableMessage(copy.restriction))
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

    private func unavailableMessage(_ restriction: DuplicatePreviewError?) -> String {
        switch restriction {
        case .unverified: "Search again to verify this copy"
        case .unsupported: "No preview for this file type"
        default: "Preview unavailable"
        }
    }
}
