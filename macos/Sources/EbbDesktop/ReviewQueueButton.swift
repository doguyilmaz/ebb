import AppKit
import SwiftUI

struct ReviewQueueButton: NSViewRepresentable {
    @ObservedObject var store: EbbStore

    func makeCoordinator() -> ReviewQueueCoordinator { ReviewQueueCoordinator(store: store) }

    func makeNSView(context: Context) -> NSButton {
        let button = NSButton(title: "Reviews", target: context.coordinator, action: #selector(ReviewQueueCoordinator.toggle(_:)))
        button.isBordered = false
        button.font = .systemFont(ofSize: 12, weight: .medium)
        button.setContentHuggingPriority(.required, for: .horizontal)
        return button
    }

    func updateNSView(_ button: NSButton, context: Context) {
        button.title = store.reviews.isEmpty ? "Reviews" : "Reviews (\(store.reviews.count))"
        button.toolTip = store.reviewQueueError == nil ? "Saved cleanup reviews" : "Saved cleanup reviews · needs attention"
        button.invalidateIntrinsicContentSize()
        context.coordinator.update(anchor: button)
    }

    static func dismantleNSView(_ button: NSButton, coordinator: ReviewQueueCoordinator) {
        button.target = nil
        button.action = nil
        coordinator.close()
    }
}
