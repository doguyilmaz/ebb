import AppKit
import SwiftUI

struct PlanReviewAttentionToggle: NSViewRepresentable {
    let count: Int
    @Binding var isOn: Bool

    func makeCoordinator() -> Coordinator { Coordinator(isOn: $isOn) }

    func makeNSView(context: Context) -> NSButton {
        let button = TideBezelButton(checkboxWithTitle: "", target: context.coordinator, action: #selector(Coordinator.change(_:)))
        button.controlSize = .small
        button.font = .systemFont(ofSize: 13)
        button.toolTip = "Show refused, failed and unprocessed items, plus history warnings."
        button.setAccessibilityIdentifier("review.results.attention")
        return button
    }

    func updateNSView(_ button: NSButton, context: Context) {
        context.coordinator.isOn = $isOn
        button.title = "Needs attention (\(count.formatted()))"
        button.state = isOn ? .on : .off
        button.isEnabled = context.environment.isEnabled
    }

    @MainActor final class Coordinator {
        var isOn: Binding<Bool>
        init(isOn: Binding<Bool>) { self.isOn = isOn }

        @objc func change(_ button: NSButton) { isOn.wrappedValue = button.state == .on }
    }
}
