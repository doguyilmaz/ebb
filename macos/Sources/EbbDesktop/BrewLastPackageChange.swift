import EbbRuntime
import Foundation

struct BrewLastPackageChange: Equatable, Identifiable {
    let id = UUID()
    let installation: BrewInstallation
    let package: BrewPackage
    let operation: BrewPackageOperation
    let heading: String?
    let title: String
    let detail: String
    let errorMessage: String?
    let recordedAt: Date
    let confirmed: Bool
    let needsAttention: Bool

    var resultSummary: String {
        let status = heading ?? title
        return needsAttention ? operationTitle + " · " + status : status
    }

    var resultDetail: String {
        guard operation == .remove, confirmed else { return detail }
        return "Reviewed versions · " + package.installed.joined(separator: ", ")
    }

    private var operationTitle: String {
        switch operation {
        case .upgrade: "Update"
        case .pin: "Pin version"
        case .unpin: "Allow updates"
        case .remove: "Remove package"
        }
    }
}
