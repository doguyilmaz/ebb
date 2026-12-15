import AppKit
import EbbCore

@MainActor
final class ExploreContentsCell: NSTableCellView {
    static let titleFont = NSFont.systemFont(ofSize: 15, weight: .medium)
    private static let titleStart: CGFloat = 42
    private static let trailingInset: CGFloat = 20
    private static let checkWidth: CGFloat = 18
    private static let checkGap: CGFloat = 10
    private static let disclosureGutter: CGFloat = 17
    private static let percent = FloatingPointFormatStyle<Double>.Percent.percent.precision(.fractionLength(0...1))
    private static let folder = symbol("folder.fill", size: 18)
    private static let file = symbol("doc.fill", size: 18)
    private static let summary = symbol("list.bullet", size: 18)
    private static let protectionSymbol = symbol(CleanupProtection.symbol, size: 13)
    private static let disclosure = symbol("chevron.right", size: 11)

    private let highlight = DiskMapRowHighlightView()
    private let openButton = ExploreContentsButton()
    private let checkbox = ExploreContentsButton()
    private let image = NSImageView()
    private let arrow = NSImageView()
    private let protection = NSImageView()
    private let name = NSTextField(wrappingLabelWithString: "")
    private let caption = NSTextField(labelWithString: "")
    private let size = NSTextField(labelWithString: "")
    private let labels = Labels()
    private var activate: (() -> Void)?
    private var changeSelection: (() -> Bool)?
    private var item: DiskMapHoverItem?

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        name.font = Self.titleFont
        name.maximumNumberOfLines = 2
        name.cell?.truncatesLastVisibleLine = true
        caption.font = .systemFont(ofSize: 13)
        caption.textColor = .secondaryLabelColor
        size.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        size.alignment = .right
        for label in [name, caption, size] {
            label.setAccessibilityElement(false)
            labels.addSubview(label)
        }
        for icon in [image, arrow] {
            icon.imageScaling = .scaleProportionallyDown
            icon.setAccessibilityElement(false)
            labels.addSubview(icon)
        }
        arrow.image = Self.disclosure
        arrow.contentTintColor = .secondaryLabelColor
        protection.image = Self.protectionSymbol
        protection.contentTintColor = .secondaryLabelColor
        protection.setAccessibilityRole(.image)
        protection.setAccessibilityElement(true)
        openButton.setButtonType(.momentaryPushIn)
        openButton.title = ""
        openButton.isBordered = false
        openButton.target = self
        openButton.action = #selector(openItem)
        checkbox.setButtonType(.switch)
        checkbox.title = ""
        checkbox.controlSize = .small
        checkbox.target = self
        checkbox.action = #selector(toggleCleanup)
        for button in [openButton, checkbox] {
            button.focusRingType = .none
            button.focusChanged = { [weak self] in self?.highlight.setKeyboardFocused($0) }
        }
        addSubview(highlight)
        addSubview(openButton)
        addSubview(labels)
        addSubview(protection)
        addSubview(checkbox)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    static func titleWidth(in cellWidth: CGFloat, showsDisclosure: Bool) -> CGFloat {
        max(0, cellWidth - trailingInset - checkWidth - checkGap - titleStart - (showsDisclosure ? disclosureGutter : 0))
    }

    func configure(entry: ExploreFolderEntry, appearance: ExploreContentsScroll.Appearance,
                   hover: DiskMapHoverState, enabled: Bool, outsideFilter: Bool = false,
                   open: @escaping () -> Void, select: @escaping () -> Bool) {
        let node = entry.node
        let value = appearance.unique ? node.unique : node.alloc
        let chosen = appearance.selectedPaths.contains(entry.path)
        let canToggle = !node.isMapSummary && (chosen || node.cleanupProtection == nil)
        let canEdit = enabled && (appearance.allowsLiveFileActions || chosen)
        if item != entry.id || !enabled {
            releaseFocus(from: openButton)
            releaseFocus(from: checkbox)
        } else if !canToggle || !canEdit {
            releaseFocus(from: checkbox)
        }
        let tint: NSColor
        if value == 0 || (node.isMapSummary && !appearance.age) { tint = .secondaryLabelColor }
        else if appearance.age { tint = EbbTheme.nativeAgeColor(modified: node.modified, now: appearance.now) }
        else { tint = EbbTheme.nativeMapBranchColor(entry.paletteIndex, mode: appearance.mode) }
        let kind = node.kind == 0 ? "\(node.files.formatted()) \(node.files == 1 ? "file" : "files")" : "File"
        let fraction = Double(value) / Double(max(1, appearance.total))
        labels.setShare(node.isMapSummary || !enabled || appearance.total == 0 ? 0 : min(1, fraction), tint: tint)
        let counts = node.isMapSummary ? "Browse contents" : kind + " · " + fraction.formatted(Self.percent)
        let detail = outsideFilter ? "Outside filter · " + counts : counts
        name.stringValue = node.mapTitle
        name.textColor = enabled ? .labelColor : .disabledControlTextColor
        caption.stringValue = detail
        caption.lineBreakMode = .byTruncatingTail
        caption.isHidden = false
        size.stringValue = DiskFormat.bytes(value)
        size.isHidden = false
        image.image = node.isMapSummary ? Self.summary : node.kind == 0 ? Self.folder : Self.file
        image.contentTintColor = tint
        image.isHidden = false
        arrow.isHidden = node.kind != 0 && !node.isMapSummary
        openButton.setAccessibilityLabel("\(node.mapTitle), \(detail), \(size.stringValue)")
        openButton.toolTip = node.isMapSummary ? "Chart summary · browse the real folder contents" : entry.path
        openButton.isHidden = false
        openButton.isEnabled = enabled
        protection.isHidden = node.cleanupProtection == nil || chosen
        protection.setAccessibilityLabel(node.cleanupProtection?.title)
        protection.toolTip = node.cleanupProtection?.explanation
        checkbox.setAccessibilityLabel((node.cleanupProtection == nil ? "Select " : "Remove from cleanup selection: ") + node.name)
        checkbox.state = chosen ? .on : .off
        checkbox.isHidden = !canToggle
        checkbox.isEnabled = canEdit
        activate = open
        changeSelection = select
        item = entry.id
        openButton.representedItem = item
        checkbox.representedItem = item
        setAccessibilityLabel(nil)
        highlight.configure(item: entry.id, state: hover, context: appearance.hoverContext,
                            selected: chosen && !node.isMapSummary, color: tint, enabled: enabled,
                            keyboardFocused: openButton.keyboardFocused || checkbox.keyboardFocused)
        needsLayout = true
    }

    func focusFromMap() -> Bool { openButton.focusFromMap() }

    func showEmpty(_ message: String) {
        releaseFocus(from: openButton)
        releaseFocus(from: checkbox)
        item = nil
        openButton.representedItem = nil
        checkbox.representedItem = nil
        activate = nil
        changeSelection = nil
        labels.setShare(0, tint: .clear)
        highlight.clearItem()
        name.stringValue = message
        name.textColor = .secondaryLabelColor
        for view in [openButton, checkbox, image, arrow, protection, caption, size] as [NSView] { view.isHidden = true }
        setAccessibilityLabel(message)
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let right = max(8, bounds.width - Self.trailingInset)
        highlight.frame = CGRect(x: 0, y: 0, width: max(0, bounds.width - 12), height: bounds.height)
        labels.frame = bounds
        if item == nil {
            name.frame = CGRect(x: 8, y: 18, width: max(0, right - 8), height: 23)
            return
        }
        let checkX = max(8, right - Self.checkWidth)
        let openRight = max(8, checkX - Self.checkGap)
        let textX = Self.titleStart
        let titleHeight: CGFloat = bounds.height >= 80 ? 38 : 20
        let y = (bounds.height - titleHeight - 22) / 2
        image.frame = CGRect(x: 8, y: y, width: 24, height: 22)
        arrow.frame = CGRect(x: openRight - 11, y: y + 3, width: 11, height: 14)
        name.frame = CGRect(x: textX, y: y, width: Self.titleWidth(in: bounds.width, showsDisclosure: !arrow.isHidden), height: titleHeight)
        let sizeWidth = min(max(0, openRight - textX), ceil(size.intrinsicContentSize.width) + 2)
        size.frame = CGRect(x: openRight - sizeWidth, y: y + titleHeight + 4, width: sizeWidth, height: 17)
        caption.frame = CGRect(x: textX, y: size.frame.minY, width: max(0, size.frame.minX - textX - 7), height: 17)
        openButton.frame = CGRect(x: 8, y: 0, width: openRight - 8, height: bounds.height)
        checkbox.frame = CGRect(x: checkX, y: (bounds.height - Self.checkWidth) / 2, width: Self.checkWidth, height: Self.checkWidth)
        protection.frame = checkbox.frame
    }

    private func releaseFocus(from button: ExploreContentsButton) {
        if let window, window.firstResponder === button { window.makeFirstResponder(nil) }
    }
    @objc private func openItem() { if !openButton.isHidden, openButton.isEnabled { activate?() } }
    @objc private func toggleCleanup() {
        if !checkbox.isHidden, checkbox.isEnabled { checkbox.state = changeSelection?() == true ? .on : .off }
    }

    private static func symbol(_ name: String, size: CGFloat) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: size, weight: .medium))
    }
    private final class Labels: NSView {
        private var share: CGFloat = 0
        private var color = NSColor.clear

        func setShare(_ value: Double, tint: NSColor) {
            guard share != value || color != tint else { return }
            share = value
            color = tint
            needsDisplay = true
        }

        override func draw(_ dirtyRect: NSRect) {
            guard share > 0, bounds.height >= 60 else { return }
            let start = ExploreContentsCell.titleStart
            let end = bounds.width - ExploreContentsCell.trailingInset - ExploreContentsCell.checkWidth - ExploreContentsCell.checkGap
            guard end > start else { return }
            let track = NSRect(x: start, y: bounds.height - 7, width: end - start, height: 3)
            EbbTheme.nativeLine.setFill()
            NSBezierPath(roundedRect: track, xRadius: 1.5, yRadius: 1.5).fill()
            color.setFill()
            var fill = track
            fill.size.width *= share
            NSBezierPath(roundedRect: fill, xRadius: 1.5, yRadius: 1.5).fill()
        }

        override var isFlipped: Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}

@MainActor
final class ExploreContentsButton: NSButton {
    var focusChanged: ((Bool) -> Void)?
    var representedItem: DiskMapHoverItem?
    private(set) var keyboardFocused = false

    func focusFromMap() -> Bool {
        guard isEnabled, let window, window.makeFirstResponder(self), window.firstResponder === self else { return false }
        keyboardFocused = true
        focusChanged?(true)
        return true
    }

    override func becomeFirstResponder() -> Bool {
        guard super.becomeFirstResponder() else { return false }
        let event = NSApp.currentEvent?.type
        keyboardFocused = event != .leftMouseDown && event != .leftMouseUp
        focusChanged?(keyboardFocused)
        return true
    }
    override func resignFirstResponder() -> Bool {
        guard super.resignFirstResponder() else { return false }
        keyboardFocused = false
        focusChanged?(false)
        return true
    }
    override func keyDown(with event: NSEvent) {
        if isEnabled, event.keyCode == 36 || event.keyCode == 76 { performClick(nil) }
        else { super.keyDown(with: event) }
    }
}
