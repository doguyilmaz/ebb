enum BrewReviewContext {
    case packages, applications
    var catalogTitle: String { self == .applications ? "Check for app updates" : "Refresh the Homebrew catalog" }
    var catalogAction: String { self == .applications ? "Check for updates" : "Refresh catalog" }
}
