import AppKit
import EbbRuntime

@MainActor
struct BrewPackageStatus {
    let title: String
    let color: NSColor

    init(_ package: BrewPackage, activity: BrewPackageActivity?, historical: Bool = false) {
        if let activity, activity.packageID == package.id {
            title = activity.title
            color = activity.needsAttention ? EbbTheme.nativeWarning : EbbTheme.nativeTide
        } else if historical {
            title = "Earlier package record"
            color = .secondaryLabelColor
        } else if let block = package.reportedUpgradeBlock {
            title = block.title
            color = EbbTheme.nativeWarning
        } else {
            title = package.status
            color = package.canUpgrade ? EbbTheme.nativeTide : .secondaryLabelColor
        }
    }
}
