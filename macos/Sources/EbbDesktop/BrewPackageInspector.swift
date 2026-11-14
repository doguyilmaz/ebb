import EbbRuntime
import SwiftUI

struct BrewPackageInspector: View {
    let package: BrewPackage
    let enabled: Bool
    let review: () -> Void
    @State private var fullDescription = false
    var body: some View {
        VStack(spacing: 0) {
            WorkspaceScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: package.kind == .formula ? "terminal" : "app.dashed").font(.system(size: 28)).foregroundStyle(EbbTheme.tide).frame(width: 42, height: 46)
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
                    } else if package.kind == .cask {
                        Text("Application, font and plugin updates are listed for reference. Use the app’s updater or Homebrew directly to update them.").font(.system(size: 14)).foregroundStyle(EbbTheme.secondary)
                    }
                    if !package.dependencies.isEmpty { info("Declared dependencies", package.dependencies.joined(separator: " · ")) }
                }.padding(26).frame(maxWidth: .infinity, alignment: .leading)
            }
            Divider()
            HStack {
                Text(package.canUpgrade ? "Review before making changes" : "This package is kept unchanged here")
                    .font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 12)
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
