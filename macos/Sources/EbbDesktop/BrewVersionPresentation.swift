import EbbRuntime

struct BrewVersionPresentation {
    static let installedTitle = "Installed through Homebrew"
    static let catalogTitle = "Version in catalog"
    static let appTitle = "App version reported by Homebrew"

    let installed: String
    let catalog: String
    let reportedApp: String?
    let comparisonTarget: String?

    init(_ package: BrewPackage) {
        installed = package.installed.isEmpty ? "Not reported" : package.installed.joined(separator: ", ")
        catalog = package.available ?? "Not reported"
        reportedApp = package.cask?.bundleVersion
        comparisonTarget = package.reportsUpdate && !package.installed.isEmpty ? package.available : nil
    }

    var summary: String {
        let packageVersions = "\(Self.installedTitle): \(installed) · \(Self.catalogTitle): \(catalog)"
        guard let reportedApp else { return packageVersions }
        return packageVersions + " · \(Self.appTitle): \(reportedApp)"
    }
}
