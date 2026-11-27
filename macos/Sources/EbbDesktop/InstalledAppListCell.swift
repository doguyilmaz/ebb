import AppKit
import EbbCore

final class InstalledAppListCell: NSTableCellView {
    let icon = AppIconNSView()
    let name = NSTextField(labelWithString: "")
    let detail = NSTextField(labelWithString: "")
    private let runningIndicator = NSView()
    private var accessibilityName = ""
    private(set) var representedPath: String?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        name.font = .systemFont(ofSize: 15, weight: .semibold); name.textColor = .labelColor
        detail.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular); detail.textColor = .secondaryLabelColor
        name.lineBreakMode = .byTruncatingTail; detail.lineBreakMode = .byTruncatingMiddle
        for label in [name, detail] { label.maximumNumberOfLines = 1; label.setAccessibilityElement(false) }
        runningIndicator.wantsLayer = true; runningIndicator.layer?.cornerRadius = 3
        runningIndicator.setAccessibilityElement(false)
        for view in [icon, name, detail, runningIndicator] { addSubview(view) }
        setAccessibilityElement(true); setAccessibilityRole(.staticText)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(app: InstalledApp, running: Bool) {
        configure(entry: .scanned(app), running: running)
    }

    func configure(entry app: ApplicationLibraryEntry, running: Bool, caption: String? = nil) {
        representedPath = app.path
        name.stringValue = app.name
        let parent = URL(fileURLWithPath: app.path).deletingLastPathComponent().lastPathComponent
        let size = app.measuredBytes.map(DiskFormat.bytes)
        detail.stringValue = caption ?? size.map { $0 + " · " + parent } ?? parent
        detail.font = caption == nil ? .monospacedDigitSystemFont(ofSize: 13, weight: .regular) : .systemFont(ofSize: 13)
        accessibilityName = app.name + ", " + (caption ?? size ?? "Not checked") + ", " + app.path + (app.apple ? ", Apple app" : "")
        icon.configure(path: app.path, name: app.name, revision: app.iconRevision, bundleID: app.bundleId)
        setRunning(running)
        toolTip = app.name + "\n" + app.path
        needsLayout = true
    }
    func setRunning(_ running: Bool) {
        runningIndicator.isHidden = !running
        setAccessibilityLabel(accessibilityName + (running ? ", Running" : ""))
        needsLayout = true; needsDisplay = true
    }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance(); needsLayout = true
    }
    override func layout() {
        super.layout()
        icon.frame = CGRect(x: 18, y: (bounds.height - 44) / 2, width: 44, height: 44)
        let width = max(0, bounds.width - 94)
        name.frame = CGRect(x: 74, y: bounds.midY + 1, width: max(0, width - (runningIndicator.isHidden ? 0 : 12)), height: 21)
        detail.frame = CGRect(x: 74, y: bounds.midY - 23, width: width, height: 19)
        runningIndicator.frame = CGRect(x: bounds.width - 25, y: bounds.midY + 9, width: 6, height: 6)
        effectiveAppearance.performAsCurrentDrawingAppearance { runningIndicator.layer?.backgroundColor = NSColor.systemGreen.cgColor }
    }
    func detach() { icon.detach(); representedPath = nil; accessibilityName = ""; toolTip = nil; setAccessibilityLabel(nil) }
}
