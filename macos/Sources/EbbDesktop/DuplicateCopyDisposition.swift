enum DuplicateCopyDisposition {
    case keeper
    case proposed
    case retained
    case skipped

    init(isKeeper: Bool, leftInPlace: Bool, matchSkipped: Bool) {
        if isKeeper { self = .keeper }
        else if matchSkipped { self = .skipped }
        else if leftInPlace { self = .retained }
        else { self = .proposed }
    }

    var title: String {
        switch self {
        case .keeper: "Kept copy"
        case .proposed: "Compare with"
        case .retained: "Stays in place"
        case .skipped: "Match skipped"
        }
    }

    var showsSavings: Bool { self == .proposed }
}
