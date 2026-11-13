import EbbCore
import Foundation

enum AppInventoryEncoding {
    static func data(apps: [InstalledApp], scan: Meta?, format: AppExportFormat, exportedAt: Date = Date()) throws -> Data {
        if format == .json {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            encoder.dateEncodingStrategy = .iso8601
            return try encoder.encode(AppInventoryDocument(exportedAt: exportedAt, scannedAt: scan?.time, scanRoot: scan?.root, apps: apps))
        }
        let header = ["Name", "Version", "Bundle identifier", "Application location", "App bytes", "Related file bytes", "Apple app kept", "Authorization required", "Shared locations"]
        let rows = apps.map { app in
            [app.name, app.version ?? "", app.bundleId, app.path, String(app.bytes), String(app.leftoverBytes), String(app.apple), String(app.requiresAuthorization), app.sharedPaths.joined(separator: "; ")]
        }
        let text = ([header] + rows).map { $0.map(cell).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
        return Data(("\u{feff}" + text).utf8)
    }

    private static func cell(_ value: String) -> String {
        // CSV is for spreadsheet viewing; JSON keeps exact machine-readable
        // strings. A leading text tab keeps formula-like app metadata literal
        // on initial Excel import. Quoting alone does not do that.
        let first = value.drop(while: { $0.isWhitespace }).first
        let formula = first.map { "=+-@＝＋－＠".contains($0) } ?? false
        let control = value.first.map { "\t\r\n".contains($0) } ?? false
        let literal = (formula || control ? "\t" : "") + value
        return "\"" + literal.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
