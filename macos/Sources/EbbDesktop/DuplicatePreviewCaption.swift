import AppKit
import EbbCore
import SwiftUI

/// A bounded native caption: long names/locations cannot push the size and
/// date beyond either preview. Full identity remains available to accessibility
/// and in the tooltip; the shorter location is presentation only.
struct DuplicatePreviewCaption: NSViewRepresentable {
    let copy: DuplicateCopy
    let root: String?
    let disposition: DuplicateCopyDisposition
    let comparedWith: DuplicateCopy

    func makeNSView(context: Context) -> DuplicateCaptionView { DuplicateCaptionView() }
    func updateNSView(_ view: DuplicateCaptionView, context: Context) {
        view.configure(copy: copy, root: root, disposition: disposition, comparedWith: comparedWith.path, otherDate: comparedWith.mtime)
    }
    @available(macOS 13.0, *)
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: DuplicateCaptionView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 0, height: 58)
    }
}
