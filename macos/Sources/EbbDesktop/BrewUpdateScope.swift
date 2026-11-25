import EbbRuntime

enum BrewUpdateScope: String, CaseIterable {
    case all = "Reported"
    case reviewable = "Reviewable"
    case needsAttention = "Needs attention"

    func includes(_ package: BrewPackage) -> Bool {
        switch self {
        case .all: true
        case .reviewable: package.canUpgrade
        case .needsAttention: !package.canUpgrade
        }
    }
}
