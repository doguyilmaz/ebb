import AppKit
import EbbCore

final class InstalledAppListCell: NSTableCellView {
    let icon = AppIconNSView()
    let name = NSTextField(labelWithString: "")
    let detail = NSTextField(labelWithString: "")
    let detailStatus = NSTextField(labelWithString: "")
    private let runningIndicator = NSView()
    private var accessibilityName = ""
    private(set) var representedPath: String?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        name.font = .systemFont(ofSize: 15, weight: .semibold); name.textColor = .labelColor
        detail.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular); detail.textColor = .secondaryLabelColor
        detailStatus.font = .systemFont(ofSize: 11); detailStatus.textColor = .secondaryLabelColor
        name.lineBreakMode = .byTruncatingTail
        for label in [detail, detailStatus] { label.lineBreakMode = .byTruncatingMiddle }
        for label in [name, detail, detailStatus] { label.maximumNumberOfLines = 1; label.setAccessibilityElement(false) }
        runningIndicator.wantsLayer = true; runningIndicator.layer?.cornerRadius = 3
        runningIndicator.setAccessibilityElement(false)
        for view in [icon, name, detail, detailStatus, runningIndicator] { addSubview(view) }
        setAccessibilityElement(true); setAccessibilityRole(.staticText)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    func configure(app: InstalledApp, running: Bool) {
        configure(entry: .scanned(app), running: running)
    }

    func configure(entry app: ApplicationLibraryEntry, running: Bool, caption: String? = nil, installationHint: String? = nil, cachedIconOnly: Bool = false) {
        representedPath = app.path
        name.stringValue = app.name
        let size = app.measuredBytes.map(DiskFormat.bytes)
        if let installationHint {
            detail.stringValue = installationHint
            detailStatus.stringValue = caption ?? size ?? "Not checked"
        } else {
            if let caption {
                detail.stringValue = caption
            } else {
                let directory = (app.path as NSString).deletingLastPathComponent
                let parent = (directory as NSString).lastPathComponent
                detail.stringValue = size.map { $0 + " · " + parent } ?? parent
            }
            detailStatus.stringValue = ""
        }
        detail.font = caption == nil && installationHint == nil ? .monospacedDigitSystemFont(ofSize: 13, weight: .regular) : .systemFont(ofSize: 13)
        accessibilityName = [app.name, installationHint, caption ?? size ?? "Not checked", app.path].compactMap { $0 }.joined(separator: ", ") + (app.apple ? ", Apple app" : "")
        icon.configure(path: app.path, name: app.name, revision: app.iconRevision, bundleID: app.bundleId, cachedOnly: cachedIconOnly)
        setRunning(running)
        toolTip = app.locationHelp(installationHint: installationHint)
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
        detailStatus.isHidden = detailStatus.stringValue.isEmpty
        let expanded = !detailStatus.isHidden
        let top = expanded ? bounds.midY + 6 : bounds.midY + 1
        name.frame = CGRect(x: 74, y: top, width: max(0, width - (runningIndicator.isHidden ? 0 : 12)), height: 21)
        detail.frame = CGRect(x: 74, y: expanded ? top - 16 : bounds.midY - 23, width: width, height: expanded ? 16 : 19)
        detailStatus.frame = CGRect(x: 74, y: top - 32, width: width, height: 16)
        runningIndicator.frame = CGRect(x: bounds.width - 25, y: top + 8, width: 6, height: 6)
        effectiveAppearance.performAsCurrentDrawingAppearance { runningIndicator.layer?.backgroundColor = NSColor.systemGreen.cgColor }
    }
    func detach() { icon.detach(); representedPath = nil; accessibilityName = ""; toolTip = nil; setAccessibilityLabel(nil) }
}
