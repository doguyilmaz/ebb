import AppKit

final class SourceConnectionCell: NSTableCellView {
    let from = NSTextField(labelWithString: "")
    let to = NSTextField(labelWithString: "")
    let size = NSTextField(labelWithString: "")
    override init(frame frameRect: NSRect) {
        super.init(frame:frameRect)
        from.font = .systemFont(ofSize:14,weight:.medium); to.font = .systemFont(ofSize:13); to.textColor = .secondaryLabelColor
        size.font = .monospacedDigitSystemFont(ofSize:13,weight:.regular); size.alignment = .right
        for label in [from,to,size] {label.maximumNumberOfLines = 1; label.lineBreakMode = .byTruncatingMiddle; addSubview(label)}
    }
    required init?(coder: NSCoder) {fatalError("init(coder:) is not supported")}
    func configure(_ connection: SourceConnection) {
        from.stringValue = connection.from.sourceTitle; to.stringValue = "→ " + connection.to.sourceTitle; size.stringValue = DiskFormat.bytes(connection.bytes)
        toolTip = connection.label + " · " + size.stringValue; setAccessibilityLabel(toolTip)
    }
    override func layout() {
        super.layout()
        from.frame = CGRect(x:16,y:32,width:max(0,bounds.width-116),height:20)
        to.frame = CGRect(x:16,y:10,width:max(0,bounds.width-116),height:19)
        size.frame = CGRect(x:max(0,bounds.width-92),y:23,width:76,height:19)
    }
}
