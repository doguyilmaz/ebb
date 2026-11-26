import EbbRuntime

enum BrewWork: Equatable {
    case reading, preparing, refreshing, upgrading(String), pinning(String), unpinning(String), removing(String), stopping
    init(action: BrewReviewAction) {
        switch action {
        case .refreshCatalog: self = .refreshing
        case .upgrade(let package): self = .upgrading(package.name)
        case .pin(let package): self = .pinning(package.name)
        case .unpin(let package): self = .unpinning(package.name)
        case .remove(let package, _): self = .removing(package.name)
        }
    }
    var title: String {
        switch self {
        case .reading: "Reading Homebrew…"
        case .preparing: "Preparing the Homebrew review…"
        case .refreshing: "Refreshing Homebrew’s catalog…"
        case .upgrading(let name): "Updating \(name)…"
        case .pinning(let name): "Keeping \(name)’s Homebrew version…"
        case .unpinning(let name): "Allowing Homebrew updates for \(name)…"
        case .removing(let name): "Removing \(name) through Homebrew…"
        case .stopping: "Stopping Homebrew…"
        }
    }
    var completion: String {
        switch self {
        case .reading: "Installed versions read · update information may be cached"
        case .refreshing: "Homebrew catalog refreshed · installed inventory checked"
        case .pinning(let name): "\(name) pinned · Homebrew updates are paused"
        case .unpinning(let name): "\(name) unpinned · Homebrew updates are allowed"
        case .removing(let name): "\(name) removed · installed inventory checked again"
        default: "Homebrew finished · inventory read again"
        }
    }

    var packageCompletionHeading: String? {
        switch self {
        case .pinning: "Version pinned"
        case .unpinning: "Updates allowed"
        case .removing: "Removed"
        default: nil
        }
    }
}
