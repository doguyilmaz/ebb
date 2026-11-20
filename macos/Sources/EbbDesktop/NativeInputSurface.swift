import AppKit

class NativeInputSurface: NSView {
    let field: NSTextField

    init(field: NSTextField) {
        self.field = field
        super.init(frame: .zero)
        field.isBezeled = false
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        addSubview(field)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    var outlineBounds: NSRect { bounds }

    override func draw(_ dirtyRect: NSRect) {
        let focused = field.isEnabled && window?.isKeyWindow == true && field.currentEditor() != nil
        let increasedContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        let width = focused || increasedContrast ? 1 : 1 / (window?.backingScaleFactor ?? 1)
        let outline = NSBezierPath(roundedRect: outlineBounds.insetBy(dx: width / 2, dy: width / 2), xRadius: 8, yRadius: 8)
        EbbTheme.nativeRaised.setFill()
        outline.fill()
        let edge = focused ? EbbTheme.nativeTide : increasedContrast ? .secondaryLabelColor : EbbTheme.nativeLine
        edge.setStroke()
        outline.lineWidth = width
        outline.stroke()
    }

    override func mouseDown(with event: NSEvent) {
        if field.isEnabled { window?.makeFirstResponder(field) }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        let center = NotificationCenter.default
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
            if let window { center.removeObserver(self, name: name, object: window) }
            if let newWindow {
                center.addObserver(self, selector: #selector(redraw), name: name, object: newWindow)
            }
        }
    }

    @objc private func redraw(_ notification: Notification) { needsDisplay = true }
}
