import EbbRuntime
import SwiftUI

struct BrewPackageInspector: View {
    let package: BrewPackage
    let enabled: Bool
    var installed = true
    var hasInventory = true
    var needsRead = false
    var inventoryShowsEarlierRead = false
    var activity: BrewPackageActivity?
    var recentChange: BrewLastPackageChange?
    var reveal: (String) -> Void = { _ in }
    var manage: (BrewPackageOperation) -> Void = { _ in }
    let review: () -> Void
    @State private var showNotes = false
    var body: some View {
        VStack(spacing: 0) {
            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    HStack(alignment: .top, spacing: 14) {
                        if let path = package.cask?.applicationPaths.first { InstalledAppIcon(path: path, name: package.name, size: 42) }
                        else { Image(systemName: package.kind == .formula ? "terminal" : package.cask?.artifactKinds.contains("font") == true ? "textformat" : "shippingbox").font(.system(size: 28)).foregroundStyle(EbbTheme.tide).frame(width: 42, height: 46) }
                        VStack(alignment: .leading, spacing: 7) {
                            Text(package.name).font(EbbTheme.title).lineLimit(2).truncationMode(.middle)
                                .help(package.name).textSelection(.enabled).accessibilityAddTraits(.isHeader)
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(package.token).lineLimit(2).truncationMode(.middle)
                                    .help(package.token).textSelection(.enabled)
                                Text("·").accessibilityHidden(true)
                                Text(package.isApplicationCask ? "App package" : package.kind.title).fixedSize()
                            }.font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
                        }
                    }
                    BrewPackageVersions(package: package, earlierInventory: needsRead || inventoryShowsEarlierRead, historicalPackage: !installed,
                                        activity: activity)
                    if !package.summary.isEmpty {
                        BrewPackageDescription(text: package.summary)
                    }
                    if package.selfUpdating {
                        Text("This package has its own updater. Homebrew’s installed version can differ from the app’s current version.").font(.system(size: 14)).foregroundStyle(EbbTheme.secondary)
                    }
                    if let cask = package.cask {
                        if !cask.locationsComplete && waitingUpdate != .unknownCaskLocations {
                            Text("Homebrew didn’t report all application locations.").font(EbbTheme.body).foregroundStyle(EbbTheme.secondary)
                        }
                        if !cask.hasChecksum && waitingUpdate != .missingChecksum {
                            Text("Homebrew didn’t publish a checksum for this package.").font(EbbTheme.body).foregroundStyle(EbbTheme.secondary)
                        }
                        if !cask.applicationPaths.isEmpty { BrewApplicationLocations(paths: cask.applicationPaths, reveal: reveal) }
                        if cask.usesInstaller || cask.usesScripts { Text("This package includes installer or script steps. Dependencies and services can also change.").font(.system(size: 14)).foregroundStyle(EbbTheme.secondary) }
                        if let notes = cask.notes, !notes.isEmpty { Button("Package notes…") { showNotes = true }.font(.system(size: 13)).popover(isPresented: $showNotes) { BrewPackageNotes(text: notes) } }
                    }
                    if !package.dependencies.isEmpty {
                        Divider()
                        BrewPackageDependencies(dependencies: package.dependencies).id(package.id)
                    }
                }.padding(26).frame(maxWidth: .infinity, alignment: .leading)
            }
            // A different package starts with its identity and versions visible.
            // Keep this reading surface intact for refreshes of the same package.
            .id(package.id)
            WorkspaceDivider()
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    if let recentChange {
                        BrewLastPackageChangeButton(change: recentChange, title: resultTitle(recentChange))
                            .id(recentChange.id)
                    }
                    Text(footerTitle)
                        .foregroundStyle(needsRead || waitingUpdate != nil ? EbbTheme.warning : EbbTheme.secondary)
                        .lineLimit(recentChange == nil ? 2 : 1).help(footerTitle)
                }.font(EbbTheme.caption)
                Spacer(minLength: 12)
                Menu("Manage…") {
                    if package.pinned == true { Button("Allow Homebrew updates…") { manage(.unpin) }.disabled(!package.canUnpin) }
                    else { Button("Keep this version…") { manage(.pin) }.disabled(!package.canPin) }
                    Divider()
                    Button("Remove package…", role: .destructive) { manage(.remove) }.disabled(!package.canRemove)
                }.disabled(!canChange).fixedSize().help(package.pinned == true ? "Allow updates before removing this package" : "Review pinning or removing this Homebrew package")
                if installed && package.canUpgrade {
                    Button("Review update…", action: review).buttonStyle(EbbButtonStyle(tone: .primary)).disabled(!canChange).fixedSize()
                }
            }.padding(.horizontal, 20).frame(height: 62)
        }.onChange(of: package.id) { _ in showNotes = false }
    }

    private var canChange: Bool { enabled && installed && !needsRead }
    private func resultTitle(_ change: BrewLastPackageChange) -> String {
        if let heading = change.heading { return "Last result · " + heading }
        return change.needsAttention ? "Last result · Needs attention" : "Last result…"
    }

    private var waitingUpdate: BrewUpgradeBlock? { installed ? package.reportedUpgradeBlock : nil }
    private var footerTitle: String {
        if needsRead { return "Read inventory again to review a change" }
        if !installed { return hasInventory ? "Absent from the latest inventory" : "No current inventory to check" }
        if let waitingUpdate { return waitingUpdate.guidance }
        return "Changes are reviewed first"
    }
}
