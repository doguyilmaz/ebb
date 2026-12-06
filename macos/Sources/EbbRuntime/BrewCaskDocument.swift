import Foundation

struct BrewCaskDocument: Decodable {
    let token: String
    let full_token: String?
    let name: [String]
    let desc: String?
    let installed: String?
    let version: String?
    let outdated: Bool?
    let pinned: Bool?
    let disabled: Bool?
    let auto_updates: Bool?
    let bundle_short_version: String?
    let bundle_version: String?
    let sha256: String?
    let caveats: String?
    let artifacts: [BrewCaskArtifact]?
    func package() throws -> BrewPackage? {
        guard let installed, !installed.isEmpty else { return nil }
        let id = full_token ?? token
        guard BrewInventoryDocument.validToken(id) else { throw BrewError.invalidInventory }
        let reportedAppVersion = bundle_short_version.flatMap { $0.isEmpty ? nil : $0 }
        let available = version.flatMap { $0.isEmpty ? nil : $0 }
        let details = BrewCaskDetails(applicationPaths: Array(Set(artifacts?.compactMap(\.applicationPath) ?? [])).sorted(), locationsComplete: artifacts != nil && !(artifacts?.contains(where: \.hasUnresolvedApplication) ?? true), artifactKinds: Array(Set(artifacts?.flatMap(\.kinds) ?? [])).sorted(), bundleVersion: reportedAppVersion, bundleBuild: bundle_version, sha256: sha256, notes: caveats)
        return BrewPackage(token: id, name: name.first ?? token, kind: .cask, installed: [installed], available: available, outdated: outdated, pinned: pinned, disabled: disabled, selfUpdating: auto_updates == true, summary: desc ?? "", dependencies: [], cask: details)
    }
}
