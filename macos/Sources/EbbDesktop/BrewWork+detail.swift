extension BrewWork {
    var reportsResult: Bool {
        switch self {
        case .reading, .preparing, .stopping: false
        default: true
        }
    }
    var detail: String {
        switch self {
        case .reading: "Checking installed versions and available package information."
        case .preparing: "Checking the selected operation before asking for approval."
        case .refreshing: "Reading Homebrew’s configured sources. This may take a while."
        case .upgrading: "Homebrew is working. The installed inventory will be checked afterward."
        case .pinning, .unpinning: "Applying the version preference and checking its result."
        case .removing: "Removing the reviewed package and checking the installed inventory."
        case .stopping: "Waiting for Homebrew to stop. Completed changes are not rolled back."
        }
    }
}
