import EbbRuntime

enum BrewFilter: String, CaseIterable {
    case updates = "Updates", all = "All installed", formulae = "Command line", casks = "Applications & more"
    func includes(_ package: BrewPackage) -> Bool {
        switch self {
        case .updates: package.outdated == true && !package.selfUpdating && package.available != "latest"
        case .all: true
        case .formulae: package.kind == .formula
        case .casks: package.kind == .cask
        }
    }
}
