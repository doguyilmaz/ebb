import AppKit

/// Centers each axis independently when that axis fits inside the viewport.
final class DuplicatePreviewClipView: NSClipView {
    override func constrainBoundsRect(_ proposedBounds: NSRect) -> NSRect {
        var result = super.constrainBoundsRect(proposedBounds)
        guard let documentView else { return result }
        if proposedBounds.width >= documentView.frame.width {
            result.origin.x = (documentView.frame.width - proposedBounds.width) / 2
        }
        if proposedBounds.height >= documentView.frame.height {
            result.origin.y = (documentView.frame.height - proposedBounds.height) / 2
        }
        return result
    }
}
