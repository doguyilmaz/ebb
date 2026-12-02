import AppKit
import EbbRuntime
import SwiftUI

/// Inspects the already verified, bounded preview; this view never opens a file.
struct DuplicatePreviewCanvas: NSViewRepresentable {
    let image: NSImage
    let role: String
    var contentID: UUID? = nil
    var inspect: (() -> Void)? = nil
    var viewportLink: DuplicateImageViewportLink? = nil
    var viewportRequest: DuplicatePreviewRequest? = nil
    var bookmark: PhotoInspectionBookmark? = nil

    func makeNSView(context: Context) -> DuplicateImageInspectionView { DuplicateImageInspectionView() }
    func updateNSView(_ view: DuplicateImageInspectionView, context: Context) {
        view.configure(image: image, role: role, contentID: contentID, inspect: inspect)
        view.bindViewport(viewportLink, request: viewportRequest, bookmark: bookmark)
    }
    static func dismantleNSView(_ view: DuplicateImageInspectionView, coordinator: ()) {
        // SwiftUI may retain a native view for reuse after its card disappears.
        // Release the detailed bitmap and model callback at this boundary.
        view.scroll.inspect = nil
        view.bindViewport(nil)
        view.scroll.previewImage.image = nil
    }
    @available(macOS 13.0, *)
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: DuplicateImageInspectionView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 0, height: proposal.height ?? 0)
    }
}
