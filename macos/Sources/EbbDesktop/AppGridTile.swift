import AppKit
import EbbCore

final class AppGridTile: NSView {
    let icon = AppIconNSView()
    let name = NSTextField(labelWithString: "")
    let detail = NSTextField(labelWithString: "")
    var choose: (() -> Bool)?
    var selected = false { didSet { setAccessibilityValue(selected ? "Selected" : nil); needsDisplay = true } }
    var highlighted = false { didSet { needsDisplay = true } }
    private var hovered = false
    private var running = false
    private var tracking: NSTrackingArea?
    private(set) var representedPath: String?
    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        name.font = .systemFont(ofSize: 14, weight: .medium); name.textColor = .labelColor
        detail.font = .systemFont(ofSize: 12); detail.textColor = .secondaryLabelColor
        for label in [name, detail] {
            label.alignment = .center; label.maximumNumberOfLines = 2
            label.cell?.usesSingleLineMode = false; label.cell?.isScrollable = false; label.cell?.wraps = true
            label.lineBreakMode = .byWordWrapping; label.setAccessibilityElement(false)
            addSubview(label)
        }
        addSubview(icon)
        setAccessibilityElement(true); setAccessibilityRole(.button)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(_ app: ApplicationLibraryEntry, running: Bool, caption: String?) {
        representedPath = app.path; self.running = running
        name.stringValue = app.name
        let parent = URL(fileURLWithPath: app.path).deletingLastPathComponent().lastPathComponent
        detail.stringValue = caption ?? app.measuredBytes.map { DiskFormat.bytes($0) + " · " + parent } ?? parent
        icon.configure(path: app.path, name: app.name, revision: app.iconRevision, bundleID: app.bundleId)
        toolTip = app.name + "\n" + app.path
        setAccessibilityLabel(app.name + ", " + detail.stringValue + ", " + app.path + (running ? ", Running" : ""))
        needsDisplay = true; needsLayout = true
    }
    override func layout() {
        super.layout()
        icon.frame = NSRect(x: (bounds.width - 48) / 2, y: 12, width: 48, height: 48)
        name.frame = NSRect(x: 8, y: 70, width: max(0, bounds.width - 16), height: 36)
        detail.frame = NSRect(x: 8, y: 112, width: max(0, bounds.width - 16), height: 32)
    }
    override func draw(_ dirtyRect: NSRect) {
        if selected || highlighted || hovered {
            (selected || highlighted ? EbbTheme.nativeTide.withAlphaComponent(0.13) : NSColor.labelColor.withAlphaComponent(0.035)).setFill()
            NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 12, yRadius: 12).fill()
        }
        if selected {
            EbbTheme.nativeTide.withAlphaComponent(0.85).setFill()
            NSBezierPath(roundedRect: NSRect(x: bounds.midX - 12, y: bounds.height - 5, width: 24, height: 2.5), xRadius: 1.25, yRadius: 1.25).fill()
        }
        if running {
            NSColor.systemGreen.setFill()
            NSBezierPath(ovalIn: NSRect(x: bounds.midX + 27, y: 14, width: 6, height: 6)).fill()
        }
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self)
        addTrackingArea(area); tracking = area
    }
    override func mouseEntered(with event: NSEvent) { hovered = true; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { hovered = false; needsDisplay = true }
    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); needsDisplay = true }
    override func accessibilityPerformPress() -> Bool { choose?() ?? false }
    func clear() {
        icon.clear(); representedPath = nil; choose = nil; toolTip = nil
        name.stringValue = ""; detail.stringValue = ""; running = false; hovered = false; selected = false; highlighted = false
        setAccessibilityLabel(nil)
    }
    func detach() { clear(); icon.detach() }
}
