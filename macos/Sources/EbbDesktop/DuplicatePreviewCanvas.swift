import AppKit
import SwiftUI

/// Inspects the already verified, bounded preview; this view never opens a file.
struct DuplicatePreviewCanvas: NSViewRepresentable {
    let image: NSImage
    let role: String

    func makeNSView(context: Context) -> DuplicateImageInspectionView { DuplicateImageInspectionView() }
    func updateNSView(_ view: DuplicateImageInspectionView, context: Context) {
        view.configure(image: image, role: role)
    }
    @available(macOS 13.0, *)
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: DuplicateImageInspectionView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 0, height: proposal.height ?? 0)
    }
}
