import AppKit

class TideBezelButton: NSButton {
    // Table rows position the checkbox explicitly. AppKit's titled checkbox
    // initializer sizes it to fit twice before the row replaces that frame.
    convenience init(rowCheckboxSize size: NSControl.ControlSize) {
        self.init(frame: .zero)
        setButtonType(.switch)
        bezelStyle = .flexiblePush
        title = ""
        controlSize = size
    }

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
