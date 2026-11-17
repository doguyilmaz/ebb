import EbbRuntime
import SwiftUI

struct BrewPackageVersions: View {
    let package: BrewPackage

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(package.status).font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(package.outdated == true && !package.selfUpdating ? EbbTheme.orange : EbbTheme.tide)
                Spacer(minLength: 0)
                Text(package.kind.title).font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
            }
            HStack(alignment: .top, spacing: 24) {
                version("Installed through Homebrew", package.installed.isEmpty ? "Not reported" : package.installed.joined(separator: ", "))
                version("Version in catalog", package.available ?? "Not reported")
            }
            if let version = package.cask?.bundleVersion {
                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    Text("App version reported by Homebrew").font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
                    Text(version).font(.system(size: 14, weight: .medium)).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                }
            }
        }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
            .background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(EbbTheme.line, lineWidth: 0.5))
            .accessibilityElement(children: .contain).accessibilityLabel("Package versions")
    }

    private func version(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
            Text(value).font(.system(size: 18, weight: .medium)).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        }.frame(maxWidth: .infinity, alignment: .topLeading)
            .accessibilityElement(children: .combine)
    }
}
