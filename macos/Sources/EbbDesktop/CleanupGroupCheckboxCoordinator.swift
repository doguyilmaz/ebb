import AppKit

final class CleanupGroupCheckboxCoordinator: NSObject {
    var toggle: () -> Void
    init(toggle: @escaping () -> Void) { self.toggle = toggle }
    @objc func activate(_ sender: NSButton) { toggle() }
}
