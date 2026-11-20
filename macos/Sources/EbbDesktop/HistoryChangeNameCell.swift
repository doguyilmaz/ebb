import AppKit
import EbbCore

final class HistoryChangeNameCell: NSTableCellView {
    let symbol = NSImageView()
    let name = NSTextField(labelWithString: "")
    let location = NSTextField(labelWithString: "")
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        symbol.image = NSImage(systemSymbolName: "folder.fill", accessibilityDescription: nil); symbol.contentTintColor = EbbTheme.nativeTide
        name.font = .systemFont(ofSize: 15, weight: .medium); name.textColor = .labelColor
        location.font = .systemFont(ofSize: 13); location.textColor = .secondaryLabelColor
        for field in [name, location] { field.lineBreakMode = .byTruncatingMiddle; field.maximumNumberOfLines = 1 }
        for view in [symbol, name, location] { addSubview(view) }
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    func configure(_ change: Change, root: String) {
        let url = URL(fileURLWithPath: change.path)
        name.stringValue = url.lastPathComponent
        let parent = url.deletingLastPathComponent().path
        location.stringValue = parent == root ? DiskFormat.locationName(root) : parent.hasPrefix(root + "/") ? String(parent.dropFirst(root.count + 1)) : parent
        toolTip = change.path; setAccessibilityLabel(change.path)
    }
    override func layout() {
        super.layout()
        symbol.frame = CGRect(x: 18, y: 19, width: 20, height: 20)
        name.frame = CGRect(x: 48, y: 31, width: max(0, bounds.width - 60), height: 20)
        location.frame = CGRect(x: 48, y: 9, width: max(0, bounds.width - 60), height: 18)
    }
}
