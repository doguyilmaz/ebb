import EbbRuntime

extension BrewState {
    var statusTitle: String {
        guard let work else { return notice }
        if work == .stopping { return work.title }
        switch phase {
        case .validating: return "Checking the reviewed Homebrew change…"
        case .checkingInventory: return "Homebrew finished · checking installed versions…"
        default: return work.title
        }
    }
    var statusDetail: String {
        guard let work else { return noticeDetail }
        if work == .stopping { return work.detail }
        switch phase {
        case .validating: return "Rechecking the package and Homebrew setup before making changes."
        case .checkingInventory: return "Reading the result. The list still shows the previous inventory."
        default: return work.detail
        }
    }
}
