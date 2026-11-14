import AppKit

final class DiskMapAccessibilityElement: NSAccessibilityElement {
    private let press: @MainActor @Sendable () -> Void
    init(press: @escaping @MainActor @Sendable () -> Void) {
        self.press = press
        super.init()
    }
    override func accessibilityPerformPress() -> Bool {
        guard isAccessibilityEnabled() else { return false }
        let action = press
        DispatchQueue.main.async { action() }
        return true
    }
}
