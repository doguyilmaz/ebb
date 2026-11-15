import CryptoKit
import Foundation

/// Includes recipe fields ebb does not display, including cask uninstall steps.
/// A change to another package does not invalidate the selected package's review.
enum BrewMetadataFingerprint {
    static func read(_ data: Data) throws -> [String: Data] {
        guard let document = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let formulae = document["formulae"] as? [[String: Any]],
              let casks = document["casks"] as? [[String: Any]] else { throw BrewError.invalidInventory }
        var result: [String: Data] = [:]
        for (kind, rows) in [(BrewPackageKind.formula, formulae), (.cask, casks)] {
            for row in rows {
                let token = kind == .formula ? row["full_name"] as? String : (row["full_token"] as? String ?? row["token"] as? String)
                guard let token else { throw BrewError.invalidInventory }
                let key = kind.rawValue + ":" + token
                guard result[key] == nil else { throw BrewError.invalidInventory }
                let canonical = try JSONSerialization.data(withJSONObject: row, options: [.sortedKeys])
                result[key] = Data(SHA256.hash(data: canonical))
            }
        }
        return result
    }
}
