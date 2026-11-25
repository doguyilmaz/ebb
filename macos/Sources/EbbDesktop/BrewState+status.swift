import EbbRuntime

extension BrewState {
    var statusTitle: String {
        guard let work else { return notice }
        if work == .stopping { return activePackageName.map { "Stopping Homebrew · \($0)…" } ?? work.title }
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
        if work == .stopping { return work.detail }
        if isVerifyingResult { return "Reading fresh installed inventory for the reviewed package." }
        switch phase {
        case .validating: return "Rechecking the package and Homebrew setup before making changes."
        case .checkingInventory: return "Reading the result. The list still shows the previous inventory."
        default: return work.detail
        }
    }
}
