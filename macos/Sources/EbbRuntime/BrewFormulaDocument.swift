import Foundation

struct BrewFormulaDocument: Decodable {
    struct Installed: Decodable { let version: String }
    struct Versions: Decodable { let stable: String? }
    let name: String
    let full_name: String
    let desc: String?
    let installed: [Installed]
    let versions: Versions
    let revision: Int?
    let outdated: Bool?
    let pinned: Bool?
    let disabled: Bool?
    let dependencies: [String]?
    func package() throws -> BrewPackage? {
        guard !installed.isEmpty else { return nil }
        guard BrewInventoryDocument.validToken(full_name), !name.isEmpty, installed.allSatisfy({ !$0.version.isEmpty }) else { throw BrewError.invalidInventory }
        let revision = revision ?? 0
        let version = versions.stable.flatMap { stable in
            stable.isEmpty ? nil : stable + (revision > 0 ? "_\(revision)" : "")
        }
        return BrewPackage(token: full_name, name: name, kind: .formula, installed: installed.map(\.version), available: version, outdated: outdated, pinned: pinned, disabled: disabled, selfUpdating: false, summary: desc ?? "", dependencies: dependencies ?? [])
    }
}
