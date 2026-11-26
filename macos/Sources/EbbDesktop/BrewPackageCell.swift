import AppKit
import EbbRuntime

final class BrewPackageCell: NSTableCellView {
    let symbol = NSImageView()
    let appIcon = AppIconNSView()
    let name = NSTextField(labelWithString: "")
    let version = NSTextField(labelWithString: "")
    let status = NSTextField(labelWithString: "")
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        name.font = .systemFont(ofSize: 15, weight: .medium); name.textColor = .labelColor
        version.font = .systemFont(ofSize: 13); version.textColor = .secondaryLabelColor
        status.font = .systemFont(ofSize: 12, weight: .medium)
        for label in [name, version, status] { label.maximumNumberOfLines = 1; label.lineBreakMode = .byTruncatingMiddle; addSubview(label) }
        addSubview(symbol); addSubview(appIcon)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    func configure(_ package: BrewPackage, activity: BrewPackageActivity? = nil) {
        name.stringValue = package.name
        let current = package.cask?.bundleVersion ?? package.installed.joined(separator: ", ")
        version.stringValue = current + (package.outdated == true ? package.available.map { " → " + $0 } ?? "" : "")
        symbol.image = NSImage(systemSymbolName: package.kind == .formula ? "terminal" : "app.dashed", accessibilityDescription: nil)
        symbol.contentTintColor = EbbTheme.nativeTide
        if let path = package.cask?.applicationPaths.first { symbol.isHidden = true; appIcon.isHidden = false; appIcon.configure(path: path, name: package.name) }
        else { symbol.isHidden = false; appIcon.isHidden = true; appIcon.clear() }
        updateStatus(for: package, activity: activity)
    }
    func updateStatus(for package: BrewPackage, activity: BrewPackageActivity?) {
        if let activity, activity.packageID == package.id {
            status.stringValue = activity.title
            status.textColor = activity.needsAttention ? EbbTheme.nativeOrange : EbbTheme.nativeTide
        } else {
            let updateBlock = package.reportsUpdate ? package.upgradeBlock : nil
            status.stringValue = updateBlock?.title ?? package.status
            status.textColor = updateBlock != nil ? EbbTheme.nativeOrange
                : package.canUpgrade ? EbbTheme.nativeTide : .secondaryLabelColor
        }
        toolTip = package.name + " · " + package.token + " · " + version.stringValue + " · " + status.stringValue
        setAccessibilityLabel(toolTip)
    }
    override func layout() {
        super.layout()
        symbol.frame = CGRect(x: 18, y: 29, width: 19, height: 19)
        appIcon.frame = CGRect(x: 15, y: 25, width: 28, height: 28)
        let width = max(0, bounds.width - 64)
        name.frame = CGRect(x: 50, y: 49, width: width, height: 20)
        version.frame = CGRect(x: 50, y: 27, width: width, height: 19)
        status.frame = CGRect(x: 50, y: 7, width: width, height: 18)
    }
}
