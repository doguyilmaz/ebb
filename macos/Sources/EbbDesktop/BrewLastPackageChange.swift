import EbbRuntime
import Foundation

struct BrewLastPackageChange: Equatable, Identifiable {
    let id = UUID()
    let installation: BrewInstallation
    let package: BrewPackage
    let heading: String?
    let title: String
    let detail: String
    let recordedAt: Date
    let needsAttention: Bool
}
