import EbbRuntime

extension BrewState {
    var inventoryShowsEarlierRead: Bool {
        inventoryNeedsRefresh || phase == .applying || phase == .checkingInventory
    }

    var packageActivity: BrewPackageActivity? {
        guard let package = operationPackage else { return nil }
        let title = work == nil ? packageResultHeading ?? error.map { _ in "Needs attention" } : packageStatusHeading
        guard let title else { return nil }
        return BrewPackageActivity(packageID: package.id, title: title,
                                   needsAttention: error != nil || needsResultVerification || resultConfirmed == false)
    }

    var packageStatusHeading: String? {
        guard activePackageName != nil, let work else { return nil }
        if work == .stopping {
            if isReadingOperationResult { return "Stopping verification" }
            return workBeforeStop == .preparing ? "Cancelling review" : "Stopping Homebrew"
        }
        if isVerifyingResult || phase == .checkingInventory { return "Verifying result" }
        if phase == .validating { return "Checking setup" }
        switch work {
        case .preparing: return "Preparing review"
        case .upgrading: return "Updating"
        case .pinning: return "Pinning version"
        case .unpinning: return "Unpinning version"
        case .removing: return "Removing"
        default: return nil
        }
    }

    var statusTitle: String {
        guard let work else { return notice }
        if work == .stopping {
            if isReadingOperationResult {
                return activePackageName.map { "Stopping verification · \($0)…" } ?? "Stopping inventory check…"
            }
            if workBeforeStop == .reading { return "Stopping inventory read…" }
            if workBeforeStop == .preparing { return "Cancelling review…" }
            return activePackageName.map { "Stopping Homebrew · \($0)…" } ?? work.title
        }
        if isVerifyingResult, let activePackageName { return "Checking the reviewed result for \(activePackageName)…" }
        switch phase {
        case .validating: return activePackageName.map { "Checking \($0) before the change…" } ?? "Checking the reviewed Homebrew change…"
        case .checkingInventory: return activePackageName.map { "Checking the result for \($0)…" } ?? "Homebrew finished · checking installed versions…"
        default: return work.title
        }
    }
    var statusDetail: String {
        guard let work else { return noticeDetail }
        if work == .stopping, phase == .validating { return "Stopping the checks before applying changes." }
        if work == .stopping {
            if phase == .checkingInventory { return "The command finished. Stopping the inventory check." }
            if isReadingOperationResult { return "Stopping the inventory read. The package result is still unverified." }
            if workBeforeStop == .reading { return "Stopping the installed package check." }
            if workBeforeStop == .preparing { return "The package change hasn’t started." }
            return work.detail
        }
        if isVerifyingResult { return "Reading fresh installed inventory for the reviewed package." }
        switch phase {
        case .validating: return "Rechecking the package and Homebrew setup before making changes."
        case .applying:
            if case .upgrading = work, let package = operationPackage {
                let versions = BrewVersionPresentation(package)
                if let target = versions.comparisonTarget {
                    return "Updating to \(target) · Installed \(versions.installed)"
                }
            }
            return work.detail
        case .checkingInventory: return "Reading the result. The list still shows the previous inventory."
        default: return work.detail
        }
    }
}
