import EbbRuntime

/// A read-only comparison with the reviewed package. The command and its
/// approval are consumed regardless of whether its result can be read.
struct BrewPendingVerification {
    let package: BrewPackage
    let operation: BrewPackageOperation
    let executable: String
    let commandFinished: Bool

    init?(review: BrewReview?, commandFinished: Bool) {
        guard let review, let package = review.package, let operation = review.action.operation else { return nil }
        self.package = package
        self.operation = operation
        executable = review.executable
        self.commandFinished = commandFinished
    }

    struct Outcome {
        let title: String
        let detail: String
        let confirmed: Bool
        var heading: String?
        var upgrade: BrewUpgradeResult?
    }

    func check(_ inventory: BrewInventory) -> Outcome {
        guard inventory.executable == executable else {
            return Outcome(title: "Homebrew installation changed",
                detail: "\(package.name) was reviewed in \(executable). The new inventory is from \(inventory.executable).", confirmed: false)
        }
        if operation == .upgrade {
            let result = BrewUpgradeResult(reviewed: package, inventory: inventory)
            return Outcome(title: result.title(for: package.name, observationOnly: !commandFinished),
                detail: result.detail(observationOnly: !commandFinished), confirmed: result.confirmed,
                heading: result.heading(observationOnly: !commandFinished), upgrade: result)
        }
        let observed = inventory.packages.first { $0.id == package.id }
        let confirmed: Bool
        let detail: String
        switch operation {
        case .pin, .unpin:
            let expected = operation == .pin
            confirmed = observed?.pinned == expected
            if let pinned = observed?.pinned {
                detail = pinned ? "The current inventory shows this package pinned." : "The current inventory shows this package unpinned."
            } else {
                detail = observed == nil ? "The package is absent from the current inventory." : "The current inventory doesn’t report its pin state."
            }
        case .remove:
            confirmed = observed == nil
            if let versions = observed?.installed, !versions.isEmpty,
               Set(versions).isStrictSubset(of: Set(package.installed)) {
                return Outcome(title: "\(package.name) · some versions remain",
                    detail: "Still installed · \(versions.joined(separator: ", "))", confirmed: false,
                    heading: "Some versions remain")
            }
            detail = confirmed ? "The package is absent from the current inventory." : "The package is still installed in the current inventory."
        case .upgrade:
            preconditionFailure("Upgrade observations are handled above.")
        }
        let title = confirmed ? "\(package.name) · requested result verified" : "\(package.name) · requested result not confirmed"
        return Outcome(title: title, detail: detail, confirmed: confirmed,
                       heading: confirmed ? "Result verified" : "Result not confirmed")
    }
}
