import Foundation

/// Bounded, complete dry-run output; partial output cannot authorize removal.
enum BrewRemovalPreview {
    static func arguments(_ package: BrewPackage, dryRun: Bool) -> [String] {
        var value = ["uninstall", package.kind == .formula ? "--formula" : "--cask"]
        // Formula-only: Homebrew retains dependency checks with --force, and removes all kegs.
        // Never use cask --force, --zap or --ignore-dependencies.
        if package.kind == .formula && package.installed.count > 1 { value.append("--force") }
        if dryRun { value.append("--dry-run") }
        return value + [package.token]
    }
    static func dependents(_ data: Data) throws -> [String] {
        guard data.count <= 262_144, let text = String(data: data, encoding: .utf8) else { throw BrewError.invalidRemovalPreview }
        let tokens = text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard tokens.count <= 2048, tokens.allSatisfy(BrewInventoryDocument.validToken) else { throw BrewError.invalidRemovalPreview }
        return Array(Set(tokens)).sorted()
    }
    static func text(_ result: OwnedProcessOutput) throws -> String {
        guard result.output.count + result.diagnostic.utf8.count <= 131_072,
              let output = String(data: result.output, encoding: .utf8) else { throw BrewError.invalidRemovalPreview }
        let text = [output, result.diagnostic].filter { !$0.isEmpty }.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw BrewError.invalidRemovalPreview }
        return text
    }
}
