import EbbRuntime
import SwiftUI

struct BrewPackageInspector: View {
    let package: BrewPackage
    let enabled: Bool
    var reveal: (String) -> Void = { _ in }
    var manage: (BrewPackageOperation) -> Void = { _ in }
    let review: () -> Void
    @State private var fullDescription = false
    @State private var showNotes = false
    var body: some View {
        VStack(spacing: 0) {
            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    HStack(alignment: .top, spacing: 14) {
                        if let path = package.cask?.applicationPaths.first { InstalledAppIcon(path: path, name: package.name, size: 42) }
                        else { Image(systemName: package.kind == .formula ? "terminal" : package.cask?.artifactKinds.contains("font") == true ? "textformat" : "shippingbox").font(.system(size: 28)).foregroundStyle(EbbTheme.tide).frame(width: 42, height: 46) }
                        VStack(alignment: .leading, spacing: 7) {
                            Text(package.name).font(.system(size: 23, weight: .semibold)).lineLimit(2).truncationMode(.middle).help(package.name).textSelection(.enabled)
                            Text(package.token).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).textSelection(.enabled)
                        }
                    }
                    Text(package.status).font(.system(size: 14, weight: .medium)).foregroundStyle(package.outdated == true && !package.selfUpdating ? EbbTheme.orange : EbbTheme.tide)
                    if !package.summary.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(package.summary).font(.system(size: 15)).lineLimit(fullDescription ? nil : 4).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                            if package.summary.count > 220 { Button(fullDescription ? "Short description" : "Read full description") { fullDescription.toggle() }.buttonStyle(.borderless).font(.system(size: 13)) }
                        }
                    }
                    Divider()
                    info("Installed through Homebrew", package.installed.joined(separator: ", "))
                    info("Version in catalog", package.available ?? "Not reported")
                    if package.selfUpdating {
                        Text("This package has its own updater. Homebrew’s installed version can differ from the app’s current version.").font(.system(size: 14)).foregroundStyle(EbbTheme.secondary)
                    }
                    if let cask = package.cask {
                        if !cask.locationsComplete { Text("Homebrew didn’t report all application locations. Refresh its catalog and read the inventory again before reviewing an update.").font(.system(size: 14)).foregroundStyle(EbbTheme.secondary) }
                        if !cask.hasChecksum { Text("This cask has no published SHA-256 checksum. Use the app’s updater or Homebrew directly; ebb requires a checksum for cask updates.").font(.system(size: 14)).foregroundStyle(EbbTheme.secondary) }
                        if let version = cask.bundleVersion { info("App version reported by Homebrew", version) }
                        if !cask.applicationPaths.isEmpty { BrewApplicationLocations(paths: cask.applicationPaths, reveal: reveal) }
                        if cask.usesInstaller || cask.usesScripts { Text("This package includes installer or script steps. Dependencies and services can also change.").font(.system(size: 14)).foregroundStyle(EbbTheme.secondary) }
                        if let notes = cask.notes, !notes.isEmpty { Button("Package notes…") { showNotes = true }.font(.system(size: 13)).popover(isPresented: $showNotes) { BrewPackageNotes(text: notes) } }
                    }
                    if !package.dependencies.isEmpty { info("Declared dependencies", package.dependencies.joined(separator: " · ")) }
                }.padding(26).frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            HStack {
                Text("Changes are reviewed first")
                    .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 12)
                Menu("Manage…") {
                    if package.pinned == true { Button("Allow Homebrew updates…") { manage(.unpin) }.disabled(!package.canUnpin) }
                    else { Button("Keep this version…") { manage(.pin) }.disabled(!package.canPin) }
                    Divider()
                    Button("Remove package…", role: .destructive) { manage(.remove) }.disabled(!package.canRemove)
                }.disabled(!enabled).fixedSize().help(package.pinned == true ? "Allow updates before removing this package" : "Review pinning or removing this Homebrew package")
                if package.canUpgrade { Button("Review update…", action: review).disabled(!enabled).fixedSize() }
            }.padding(20).frame(minHeight: 72)
        }.onChange(of: package.id) { _ in fullDescription = false }
    }
    private func info(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
            Text(value).font(.system(size: 15)).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }
    }
}
