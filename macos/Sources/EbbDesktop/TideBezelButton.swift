import AppKit

class TideBezelButton: NSButton {
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        applyTint()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        applyTint()
    }

    private func applyTint() {
        bezelColor = EbbTheme.resolved(EbbTheme.nativeTideFill, dark: effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
    }
}
