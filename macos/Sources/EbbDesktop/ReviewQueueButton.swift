import AppKit
import SwiftUI

struct ReviewQueueButton: NSViewRepresentable {
    @ObservedObject var store: EbbStore

    func makeCoordinator() -> ReviewQueueCoordinator { ReviewQueueCoordinator(store: store) }

    func makeNSView(context: Context) -> NSButton {
        let button = ReviewQueueStatusButton(title: "Saved reviews", target: context.coordinator, action: #selector(ReviewQueueCoordinator.toggle(_:)))
        button.isBordered = false
        button.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        button.alignment = .center
        button.setContentHuggingPriority(.required, for: .horizontal)
        return button
    }

    func updateNSView(_ button: NSButton, context: Context) {
        let visible = !store.reviews.isEmpty || store.reviewQueueError != nil || store.showReviews
        let count = store.reviews.count
        let title = count == 0 ? "Saved reviews" : "\(count) saved \(count == 1 ? "review" : "reviews")"
        let hasError = store.reviewQueueError != nil
        button.title = title
        button.contentTintColor = hasError ? EbbTheme.nativeOrange : EbbTheme.nativeTide
        button.toolTip = hasError ? "Saved cleanup reviews · needs attention" : "Saved cleanup reviews"
        if let pill = button as? ReviewQueueStatusButton {
            pill.collapsed = !visible
            pill.hasWarning = hasError
        } else {
            button.isHidden = !visible
        }
        button.invalidateIntrinsicContentSize()
        context.coordinator.update(anchor: button)
    }

    static func dismantleNSView(_ button: NSButton, coordinator: ReviewQueueCoordinator) {
        button.target = nil
        button.action = nil
        coordinator.close()
    }
}

private final class ReviewQueueStatusButton: NSButton {
    var collapsed = false {
        didSet {
            guard oldValue != collapsed else { return }
            isHidden = collapsed
            invalidateIntrinsicContentSize()
        }
    }
    var hasWarning = false {
        didSet {
            if oldValue != hasWarning { needsDisplay = true }
        }
    }

    override var intrinsicContentSize: NSSize {
        if collapsed { return .zero }
        let base = super.intrinsicContentSize
        return NSSize(width: base.width + 16, height: max(20, base.height + 4))
    }

    override func draw(_ dirtyRect: NSRect) {
        guard !collapsed else { return }
        let accent = hasWarning ? EbbTheme.nativeOrange : EbbTheme.nativeTide
        let pill = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: bounds.height / 2, yRadius: bounds.height / 2)
        accent.withAlphaComponent(0.14).setFill()
        pill.fill()
        accent.withAlphaComponent(0.35).setStroke()
        pill.lineWidth = 1
        pill.stroke()
        super.draw(dirtyRect)
    }
}
