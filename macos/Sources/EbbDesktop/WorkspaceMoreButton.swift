import AppKit
import SwiftUI

final class WorkspaceMoreButton: NSPopUpButton {
    var hasSelectedSection = false
    private var hovered = false
    private var hoverTracking: NSTrackingArea?

    override init(frame buttonFrame: NSRect, pullsDown flag: Bool) {
        super.init(frame: buttonFrame, pullsDown: flag)
        isBordered = false
        focusRingType = .none
        preferredEdge = .maxX
        autoenablesItems = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    override var isFlipped: Bool { true }
    override var intrinsicContentSize: NSSize { NSSize(width: 74, height: 54) }

    override func draw(_ dirtyRect: NSRect) {
        let focused = window?.firstResponder === self
        if hovered || focused || cell?.isHighlighted == true {
            NSColor(EbbTheme.selected).withAlphaComponent(0.55).setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 10, yRadius: 10).fill()
        }
        let tint = NSColor(hasSelectedSection ? EbbTheme.tide : EbbTheme.muted)
        let symbol = NSImage(systemSymbolName: "ellipsis", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: 21, weight: .medium))?
            .withSymbolConfiguration(.init(paletteColors: [tint]))
        if let symbol {
            let size = symbol.size
            let width = min(22, size.width)
            let height = size.height * width / max(1, size.width)
            symbol.draw(in: NSRect(x: (bounds.width - width) / 2, y: 7 + (21 - height) / 2, width: width, height: height), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        }
        var attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 12, weight: .medium), .foregroundColor: tint]
        if focused { attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue }
        let caption = NSAttributedString(string: "More", attributes: attributes)
        caption.draw(at: NSPoint(x: (bounds.width - caption.size().width) / 2, y: 32))
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverTracking { removeTrackingArea(hoverTracking) }
        let area = NSTrackingArea(rect: .zero, options: [.activeInKeyWindow, .inVisibleRect, .mouseEnteredAndExited], owner: self)
        addTrackingArea(area)
        hoverTracking = area
    }

    override func mouseEntered(with event: NSEvent) { hovered = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { hovered = false; needsDisplay = true }
    override func becomeFirstResponder() -> Bool { let accepted = super.becomeFirstResponder(); needsDisplay = true; return accepted }
    override func resignFirstResponder() -> Bool { let accepted = super.resignFirstResponder(); needsDisplay = true; return accepted }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); needsDisplay = true }
}
