import EbbCore
import Foundation

enum LiveAppInventoryEncoding {
    static func data(catalogue: ApplicationCatalogue, inspection: ApplicationInspection?, format: AppExportFormat, exportedAt: Date = Date()) throws -> Data {
        let observation = inspection.flatMap { observation -> ApplicationInspection? in
            guard let report = observation.report, FilePathKey.matches(observation.path, report.application.path),
                  catalogue.apps.contains(where: { $0.matchesInspection(of: report.application) }) else { return nil }
            return observation
        }
        let report = observation?.report
        if format == .json {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            encoder.dateEncodingStrategy = .iso8601
            return try encoder.encode(LiveAppInventoryDocument(exportedAt: exportedAt, catalogue: catalogue, inspectedApplication: observation))
        }
        let header = ["Name", "Version", "Bundle identifier", "Application location", "App bytes", "Related file bytes", "macOS protected", "Authorization required"]
        let rows = catalogue.apps.map { app in
            let checked = report.flatMap { app.matchesInspection(of: $0.application) ? $0 : nil }
            let application = checked?.locations.first { $0.role == "application" && FilePathKey.matches($0.path, app.path) }?.bytes
            let data = checked?.locations.filter { $0.role == "data" }
            let related: UInt64? = data.flatMap { locations in locations.allSatisfy { $0.bytes != nil } ? locations.reduce(0) { $0 + ($1.bytes ?? 0) } : nil }
            return [app.name, app.version ?? "", app.bundleId, app.path, application.map(String.init) ?? "", related.map(String.init) ?? "", app.systemProtected.map(String.init) ?? "", String(app.requiresAuthorization)]
        }
        let text = ([header] + rows).map { $0.map(AppInventoryEncoding.cell).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
        return Data(("\u{feff}" + text).utf8)
    }
}
