import EbbRuntime

enum BrewUpgradeResult: Equatable {
    case confirmed(previous: String, installed: String)
    case unchanged(installed: String)
    case different(installed: String, reviewed: String)
    case missing

    init(reviewed package: BrewPackage, inventory: BrewInventory) {
        guard let observed = inventory.packages.first(where: { $0.id == package.id }), !observed.installed.isEmpty else {
            self = .missing
            return
        }
        let previous = Set(package.installed)
        let installed = observed.installed.joined(separator: ", ")
        if Set(observed.installed) == previous {
            self = .unchanged(installed: installed)
        } else if let expected = package.available, observed.installed.contains(expected), !previous.contains(expected) {
            self = .confirmed(previous: package.installed.joined(separator: ", "), installed: expected)
        } else {
            self = .different(installed: installed, reviewed: package.available ?? "Unreported")
        }
    }

    func title(for name: String) -> String {
        switch self {
        case .confirmed: "\(name) updated"
        case .unchanged: "\(name) · version unchanged"
        case .different: "\(name) · a different version was found"
        case .missing: "\(name) · installed version unavailable"
        }
    }

    var detail: String {
        switch self {
        case .confirmed(let previous, let installed): "Installed version verified · \(previous) → \(installed)"
        case .unchanged(let installed): "Homebrew finished. Version \(installed) is still installed."
        case .different(let installed, let reviewed): "Reviewed \(reviewed). Homebrew now reports \(installed)."
        case .missing: "Homebrew finished. Read the inventory again to check this package."
        }
    }

    var confirmed: Bool {
        if case .confirmed = self { return true }
        return false
    }
}
