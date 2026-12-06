import AppKit
import SwiftUI

struct PhotoDividerSlider: NSViewRepresentable {
    @Binding var fraction: Double
    let available: Bool
    let exit: (() -> Void)?
    let takeFocus: (() -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator(fraction: $fraction) }

    func makeNSView(context: Context) -> PhotoDividerSliderControl {
        let slider = PhotoDividerSliderControl()
        slider.minValue = 0
        slider.maxValue = 1
        slider.isContinuous = true
        slider.trackFillColor = EbbTheme.nativeTide
        slider.toolTip = "Use the arrow keys to move the focused divider."
        slider.setAccessibilityLabel("Photo comparison divider")
        slider.setAccessibilityHelp(slider.toolTip)
        slider.target = context.coordinator
        slider.action = #selector(Coordinator.valueChanged(_:))
        return slider
    }

    func updateNSView(_ slider: PhotoDividerSliderControl, context: Context) {
        context.coordinator.fraction = $fraction
        slider.exit = exit
        slider.isEnabled = available && context.environment.isEnabled
        if slider.doubleValue != fraction { slider.doubleValue = fraction }
        context.coordinator.requestFocus(slider.isEnabled ? takeFocus : nil, for: slider)
    }

    static func dismantleNSView(_ slider: PhotoDividerSliderControl, coordinator: Coordinator) {
        slider.target = nil
        slider.action = nil
        slider.exit = nil
        coordinator.requestFocus(nil, for: slider)
    }

    @MainActor
    final class Coordinator: NSObject {
        var fraction: Binding<Double>
        private var pendingFocus: (() -> Void)?
        init(fraction: Binding<Double>) { self.fraction = fraction }

        @objc func valueChanged(_ slider: NSSlider) {
            fraction.wrappedValue = slider.doubleValue
        }

        func requestFocus(_ completion: (() -> Void)?, for slider: NSSlider) {
            let schedule = pendingFocus == nil && completion != nil
            pendingFocus = completion
            guard schedule else { return }
            DispatchQueue.main.async { [weak self, weak slider] in
                guard let self, let completion = pendingFocus else { return }
                pendingFocus = nil
                guard let slider, slider.isEnabled, let window = slider.window, window.isKeyWindow,
                      window.makeFirstResponder(slider) else { return }
                completion()
            }
        }
    }
}

final class PhotoDividerSliderControl: NSSlider {
    private static let keyboardIncrement = 0.05
    private static let accessibilityIncrement = 0.1
    var exit: (() -> Void)?

    override var acceptsFirstResponder: Bool { isEnabled }

    override func mouseDown(with event: NSEvent) {
        if isEnabled { window?.makeFirstResponder(self) }
        super.mouseDown(with: event)
    }

    override func keyDown(with event: NSEvent) {
        guard isEnabled, event.modifierFlags.intersection([.command, .control, .option]).isEmpty else {
            super.keyDown(with: event)
            return
        }
        switch event.keyCode {
        case 123, 125: _ = adjust(to: doubleValue - Self.keyboardIncrement)
        case 124, 126: _ = adjust(to: doubleValue + Self.keyboardIncrement)
        case 115: _ = adjust(to: minValue)
        case 119: _ = adjust(to: maxValue)
        case 53 where exit != nil: exit?()
        default: super.keyDown(with: event)
        }
    }

    override func accessibilityValueDescription() -> String? {
        "Reference share " + doubleValue.formatted(.percent)
    }

    override func accessibilityPerformIncrement() -> Bool { adjust(to: doubleValue + Self.accessibilityIncrement) }
    override func accessibilityPerformDecrement() -> Bool { adjust(to: doubleValue - Self.accessibilityIncrement) }

    private func adjust(to value: Double) -> Bool {
        let clamped = min(maxValue, max(minValue, value))
        guard isEnabled, clamped != doubleValue else { return false }
        doubleValue = clamped
        return sendAction(action, to: target)
    }
}
