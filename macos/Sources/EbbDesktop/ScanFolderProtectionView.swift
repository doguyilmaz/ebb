import AppKit

final class ScanFolderProtectionView: NSStackView {
    private let checkbox = NSButton(checkboxWithTitle: "Keep this folder out of cleanup", target: nil, action: nil)

    var keepsFolder: Bool { checkbox.state == .on }

    override init(frame frameRect: NSRect = .zero) {
        super.init(frame: frameRect)
        let hint = NSTextField(labelWithString: "For synced folders. This saves a rule in Settings → Protection before scanning.")
        hint.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        hint.textColor = .secondaryLabelColor
        orientation = .vertical
        alignment = .leading
        spacing = 5
        edgeInsets = NSEdgeInsets(top: 8, left: 12, bottom: 8, right: 12)
        addArrangedSubview(checkbox)
        addArrangedSubview(hint)
        let contentWidth = max(checkbox.fittingSize.width, hint.fittingSize.width)
        let paddedWidth = contentWidth + edgeInsets.left + edgeInsets.right
        let size = fittingSize
        setFrameSize(NSSize(width: ceil(max(size.width, paddedWidth)), height: ceil(size.height)))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}
