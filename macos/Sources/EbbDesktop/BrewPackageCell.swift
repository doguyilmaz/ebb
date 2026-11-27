import AppKit
import EbbRuntime

final class BrewPackageCell: NSTableCellView {
    let symbol = NSImageView()
    let appIcon = AppIconNSView()
    let name = NSTextField(labelWithString: "")
    let installedVersion = NSTextField(labelWithString: "")
    let versionDirection = NSTextField(labelWithString: "→")
    let catalogVersion = NSTextField(labelWithString: "")
    let status = NSTextField(labelWithString: "")
    private var versionSummary = ""
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        name.font = .systemFont(ofSize: 15, weight: .medium); name.textColor = .labelColor
        for label in [installedVersion, catalogVersion] {
            label.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
            label.textColor = .secondaryLabelColor
        }
        versionDirection.font = .systemFont(ofSize: 13)
        versionDirection.textColor = .secondaryLabelColor
        versionDirection.alignment = .center
        status.font = .systemFont(ofSize: 12, weight: .medium)
        for label in [name, installedVersion, versionDirection, catalogVersion, status] {
            label.maximumNumberOfLines = 1
            label.lineBreakMode = .byTruncatingMiddle
            addSubview(label)
        }
        versionDirection.setAccessibilityElement(false)
        addSubview(symbol); addSubview(appIcon)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
    func configure(_ package: BrewPackage, activity: BrewPackageActivity? = nil) {
        name.stringValue = package.name
        let versions = BrewVersionPresentation(package)
        installedVersion.stringValue = versions.installed
        catalogVersion.stringValue = versions.comparisonTarget ?? ""
        catalogVersion.isHidden = versions.comparisonTarget == nil
        versionDirection.isHidden = catalogVersion.isHidden
        versionSummary = versions.summary
        needsLayout = true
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
        toolTip = package.name + " · " + package.token + " · " + versionSummary + " · " + status.stringValue
        setAccessibilityLabel(toolTip)
    }
    override func layout() {
        super.layout()
        symbol.frame = CGRect(x: 18, y: 29, width: 19, height: 19)
        appIcon.frame = CGRect(x: 15, y: 25, width: 28, height: 28)
        let width = max(0, bounds.width - 64)
        name.frame = CGRect(x: 50, y: 49, width: width, height: 20)
        layoutVersions(width: width)
        status.frame = CGRect(x: 50, y: 7, width: width, height: 18)
    }

    private func layoutVersions(width: CGFloat) {
        guard !catalogVersion.isHidden else {
            installedVersion.frame = CGRect(x: 50, y: 27, width: width, height: 19)
            return
        }
        let directionWidth = min(width, 20)
        let versionWidth = width - directionWidth
        let catalogWidth = versionLabelWidth(catalogVersion)
        let installedWidth = min(versionLabelWidth(installedVersion), versionWidth - min(catalogWidth, versionWidth / 2))
        installedVersion.frame = CGRect(x: 50, y: 27, width: installedWidth, height: 19)
        versionDirection.frame = CGRect(x: installedVersion.frame.maxX, y: 27, width: directionWidth, height: 19)
        catalogVersion.frame = CGRect(x: versionDirection.frame.maxX, y: 27, width: min(catalogWidth, versionWidth - installedWidth), height: 19)
    }

    private func versionLabelWidth(_ label: NSTextField) -> CGFloat {
        // AppKit truncates at the text cell's drawing bounds, which inset the view frame.
        ceil(label.intrinsicContentSize.width) + 6
    }
}
