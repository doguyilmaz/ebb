import EbbCore
import Foundation

enum InstalledAppsOrdering {
    static func visible(_ apps: [InstalledApp], filter: String, sort: String) -> [InstalledApp] {
        apps.filter { filter.isEmpty || $0.name.localizedCaseInsensitiveContains(filter) || $0.bundleId.localizedCaseInsensitiveContains(filter) }.sorted {
            if sort == "name" { return $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            if sort == "library", $0.leftoverBytes != $1.leftoverBytes { return $0.leftoverBytes > $1.leftoverBytes }
            if $0.bytes + $0.leftoverBytes != $1.bytes + $1.leftoverBytes { return $0.bytes + $0.leftoverBytes > $1.bytes + $1.leftoverBytes }
            return $0.path < $1.path
        }
    }
}
