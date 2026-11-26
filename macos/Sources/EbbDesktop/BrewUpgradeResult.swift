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

    func title(for name: String, observationOnly: Bool = false) -> String {
        switch self {
        case .confirmed: observationOnly ? "\(name) · reviewed version found" : "\(name) updated"
        case .unchanged: "\(name) · version unchanged"
        case .different: "\(name) · a different version was found"
        case .missing: "\(name) · installed version unavailable"
        }
    }

    func heading(observationOnly: Bool) -> String {
        switch self {
        case .confirmed: observationOnly ? "Reviewed version found" : "Updated"
        case .unchanged: "Version unchanged"
        case .different: "Different version found"
        case .missing: "Installed version unavailable"
        }
    }

    var detail: String { detail(observationOnly: false) }

    func detail(observationOnly: Bool) -> String {
        switch self {
        case .confirmed(let previous, let installed): "Installed version verified · \(installed) (was \(previous))"
        case .unchanged(let installed): observationOnly ? "The inventory still shows version \(installed)." : "Homebrew finished. Version \(installed) is still installed."
        case .different(let installed, let reviewed): "Homebrew now reports \(installed). Reviewed \(reviewed)."
        case .missing: "The current inventory doesn’t show an installed version."
        }
    }

    var confirmed: Bool {
        if case .confirmed = self { return true }
        return false
    }
}
