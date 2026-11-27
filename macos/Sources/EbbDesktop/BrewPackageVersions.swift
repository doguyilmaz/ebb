import EbbRuntime
import SwiftUI

struct BrewPackageVersions: View {
    let package: BrewPackage
    var earlierInventory = false
    var historicalPackage = false
    var activity: BrewPackageActivity?
    @State private var showingFullVersions = false

    private var installedTitle: String {
        if historicalPackage { return "Previously recorded version" }
        return earlierInventory ? "Installed at last successful read" : "Installed through Homebrew"
    }
    private let catalogTitle = "Version in catalog"
    private let bundleTitle = "App version reported by Homebrew"
    private var installed: String { package.installed.isEmpty ? "Not reported" : package.installed.joined(separator: ", ") }
    private var catalog: String { package.available ?? "Not reported" }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(activity?.title ?? (historicalPackage ? "Earlier package record" : package.status))
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(statusColor)
                Spacer(minLength: 0)
                Text(package.kind.title).font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
                Button { showingFullVersions = true } label: { Text("Full versions…").foregroundStyle(EbbTheme.tide) }
                    .buttonStyle(.borderless).font(.system(size: 13)).fixedSize()
                    .popover(isPresented: $showingFullVersions) { fullVersions }
            }
            HStack(alignment: .top, spacing: 24) {
                version(installedTitle, installed)
                version(catalogTitle, catalog)
            }
            if let bundleVersion = package.cask?.bundleVersion {
                Divider()
                version(bundleTitle, bundleVersion, size: 14)
            }
        }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(EbbTheme.line, lineWidth: 0.5))
            .accessibilityElement(children: .contain).accessibilityLabel("Package versions")
    }

    private var statusColor: Color {
        if let activity { return activity.needsAttention ? EbbTheme.orange : EbbTheme.tide }
        if historicalPackage { return EbbTheme.secondary }
        return package.outdated == true && !package.selfUpdating ? EbbTheme.orange : EbbTheme.tide
    }

    private var fullVersions: some View {
        WorkspaceScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Full versions").font(EbbTheme.heading)
                version(installedTitle, installed, size: 14, expanded: true)
                version(catalogTitle, catalog, size: 14, expanded: true)
                if let bundleVersion = package.cask?.bundleVersion {
                    version(bundleTitle, bundleVersion, size: 14, expanded: true)
                }
            }.padding(20)
        }.frame(width: 440, height: 250).background(EbbTheme.paper)
    }

    private func version(_ title: String, _ value: String, size: CGFloat = 18, expanded: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
            Text(value).font(.system(size: size, weight: .medium)).monospacedDigit()
                .lineLimit(expanded ? nil : 1).truncationMode(.middle)
                .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }.frame(maxWidth: .infinity, alignment: .topLeading)
            .accessibilityElement(children: .combine)
    }
}
