import EbbCore
import Foundation

/// One immutable result of an inventory/search/sort change, shared by the native table.
final class InstalledAppsListing: Sendable {
    let apps: [InstalledApp]
    let entries: [ApplicationLibraryEntry]
    let paths: [String]
    private let rows: [String: Int]

    init(apps: [InstalledApp]) {
        self.apps = apps
        entries = apps.map(ApplicationLibraryEntry.scanned)
        paths = apps.map(\.path)
        var positions: [String: Int] = [:]
        positions.reserveCapacity(apps.count)
        for (index, app) in apps.enumerated() where positions[app.path] == nil { positions[app.path] = index }
        rows = positions
    }

    init(catalogue: [ApplicationMetadata]) {
        apps = []
        entries = catalogue.map(ApplicationLibraryEntry.live)
        paths = catalogue.map(\.path)
        var positions: [String: Int] = [:]
        positions.reserveCapacity(catalogue.count)
        for (index, app) in catalogue.enumerated() where positions[app.path] == nil { positions[app.path] = index }
        rows = positions
    }

    func row(for path: String?) -> Int? { path.flatMap { rows[$0] } }
    func app(at path: String?) -> InstalledApp? {
        guard let row = row(for: path), case .scanned(let app) = entries[row] else { return nil }
        return app
    }
    func entry(at path: String?) -> ApplicationLibraryEntry? { row(for: path).map { entries[$0] } }
}
