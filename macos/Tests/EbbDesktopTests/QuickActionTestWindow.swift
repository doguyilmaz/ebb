import AppKit

@MainActor
final class QuickActionTestWindow: NSWindow {
    var fixtureVisible = true
    override var isVisible: Bool { fixtureVisible }
}
