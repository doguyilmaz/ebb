import EbbCore
import Foundation

actor AppInventoryExporter {
    static let shared = AppInventoryExporter()

    func write(apps: [InstalledApp], scan: Meta?, format: AppExportFormat, to url: URL) throws {
        guard url.isFileURL else { throw URLError(.unsupportedURL) }
        let data = try AppInventoryEncoding.data(apps: apps, scan: scan, format: format)
        try Task.checkCancellation()
        try data.write(to: url, options: .atomic)
    }

    func write(catalogue: ApplicationCatalogue, inspection: ApplicationInspection?, format: AppExportFormat, to url: URL) throws {
        guard url.isFileURL else { throw URLError(.unsupportedURL) }
        let data = try LiveAppInventoryEncoding.data(catalogue: catalogue, inspection: inspection, format: format)
        try Task.checkCancellation()
        try data.write(to: url, options: .atomic)
    }
}
