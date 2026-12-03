import AppKit
import EbbRuntime

final class BackgroundItemCell: NSTableCellView {
    let symbol = NSImageView()
    let appIcon = AppIconNSView()
    let name = NSTextField(labelWithString: "")
    let label = NSTextField(labelWithString: "")
    let scope = NSTextField(labelWithString: "")
    override init(frame: NSRect) {
        super.init(frame: frame)
        name.font = .systemFont(ofSize: 15, weight: .medium); name.textColor = .labelColor
        label.font = .systemFont(ofSize: 12); label.textColor = .secondaryLabelColor
        scope.font = .systemFont(ofSize: 12)
        for field in [name, label, scope] { field.maximumNumberOfLines = 1; field.lineBreakMode = .byTruncatingMiddle; addSubview(field) }
        addSubview(symbol); addSubview(appIcon)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    func configure(item: BackgroundItem, reveal: @escaping (String) -> Void = { _ in }) {
        name.stringValue = item.title
        label.stringValue = item.title == item.label ? URL(fileURLWithPath: item.path).lastPathComponent : item.label
        let status: String
        if item.status.needsReview { status = item.status.title }
        else if item.hasAmbiguousAppAssociation { status = "Multiple app matches" }
        else if item.referencesMultipleApps { status = "Several apps referenced" }
        else { status = item.status.title }
        scope.stringValue = item.scope.title + " · " + status
        symbol.image = NSImage(systemSymbolName: item.scope == .systemDaemons ? "gearshape.2" : "app.connected.to.app.below.fill", accessibilityDescription: nil)
        if let path = item.applicationPath { symbol.isHidden = true; appIcon.isHidden = false; appIcon.configure(path: path, name: item.title) }
        else { symbol.isHidden = false; appIcon.isHidden = true; appIcon.clear() }
        symbol.contentTintColor = EbbTheme.nativeTide
        scope.textColor = BackgroundItemFilter.review.includes(item) ? EbbTheme.nativeOrange : .secondaryLabelColor
        toolTip = [item.label, scope.stringValue, item.executable ?? "No target reported", item.path].joined(separator: "\n")
        setAccessibilityLabel(toolTip)
    }
    override func layout() {
        super.layout()
        symbol.frame = CGRect(x: 18, y: 28, width: 22, height: 22)
        appIcon.frame = CGRect(x: 15, y: 25, width: 28, height: 28)
        let width = max(0, bounds.width - 66)
        name.frame = CGRect(x: 52, y: 49, width: width, height: 20)
        label.frame = CGRect(x: 52, y: 28, width: width, height: 18)
        scope.frame = CGRect(x: 52, y: 8, width: width, height: 18)
    }
}
