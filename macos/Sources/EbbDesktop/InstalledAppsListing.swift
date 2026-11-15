import EbbCore
import Foundation

/// One immutable result of an inventory/search/sort change, shared by the native table.
final class InstalledAppsListing: Sendable {
    let apps: [InstalledApp]
    let paths: [String]
    private let rows: [String: Int]

    init(apps: [InstalledApp]) {
        self.apps = apps
        paths = apps.map(\.path)
        var positions: [String: Int] = [:]
        positions.reserveCapacity(apps.count)
        for (index, app) in apps.enumerated() where positions[app.path] == nil { positions[app.path] = index }
        rows = positions
    }

    func row(for path: String?) -> Int? { path.flatMap { rows[$0] } }
    func app(at path: String?) -> InstalledApp? { row(for: path).map { apps[$0] } }
}
