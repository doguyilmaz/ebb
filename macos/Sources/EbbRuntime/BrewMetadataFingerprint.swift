import CryptoKit
import Foundation

/// Includes recipe fields ebb does not display, including cask uninstall steps.
/// A change to another package does not invalidate the selected package's review.
enum BrewMetadataFingerprint {
    private static func token(in row: [String: Any], kind: BrewPackageKind) throws -> String {
        let token = kind == .formula ? row["full_name"] as? String : (row["full_token"] as? String ?? row["token"] as? String)
        guard let token else { throw BrewError.invalidInventory }
        return token
    }

    private static func rows(_ data: Data) throws -> (formulae: [[String: Any]], casks: [[String: Any]]) {
        guard let document = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let formulae = document["formulae"] as? [[String: Any]],
              let casks = document["casks"] as? [[String: Any]] else { throw BrewError.invalidInventory }
        return (formulae, casks)
    }

    static func read(_ data: Data) throws -> [String: Data] {
        let (formulae, casks) = try rows(data)
        var result: [String: Data] = [:]
        for (kind, rows) in [(BrewPackageKind.formula, formulae), (.cask, casks)] {
            for row in rows {
                let token = try token(in: row, kind: kind)
                let key = kind.rawValue + ":" + token
                guard result[key] == nil else { throw BrewError.invalidInventory }
                let canonical = try JSONSerialization.data(withJSONObject: row, options: [.sortedKeys])
                result[key] = Data(SHA256.hash(data: canonical))
            }
        }
        return result
    }

    /// Reconstruct the selected installed recipe with the same typed fields and full digest as an inventory read.
    static func installedPackage(in data: Data, matching package: BrewPackage) throws -> BrewPackage? {
        let installed = try rows(data)
        let candidates = package.kind == .formula ? installed.formulae : installed.casks
        var selected: [String: Any]?
        for row in candidates where try token(in: row, kind: package.kind) == package.token {
            guard selected == nil else { throw BrewError.invalidInventory }
            selected = row
        }
        guard let row = selected else { return nil }
        let canonical = try JSONSerialization.data(withJSONObject: row, options: [.sortedKeys])
        var match: BrewPackage?
        switch package.kind {
        case .formula: match = try JSONDecoder().decode(BrewFormulaDocument.self, from: canonical).package()
        case .cask: match = try JSONDecoder().decode(BrewCaskDocument.self, from: canonical).package()
        }
        match?.metadataDigest = Data(SHA256.hash(data: canonical))
        return match
    }
}
