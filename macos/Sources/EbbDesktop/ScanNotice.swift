enum ScanNotice: Equatable {
    case operationBusy
    case serviceChanging
    case locationUnavailable(String?)

    var needsLocationChoice: Bool {
        if case .locationUnavailable = self { return true }
        return false
    }

    var title: String {
        switch self {
        case .operationBusy: "Another task is running"
        case .serviceChanging: "Updating background service"
        case .locationUnavailable: "Scan location unavailable"
        }
    }
    var summary: String {
        switch self {
        case .operationBusy, .serviceChanging: title + " · try again shortly"
        case .locationUnavailable: title + " · choose again"
        }
    }
    var detail: String {
        switch self {
        case .operationBusy: "ebb is finishing another disk operation. Your previous results are still available. Try Scan again when it finishes."
        case .serviceChanging: "Your saved results stay available while ebb changes its background service. Try Scan again when it finishes."
        case .locationUnavailable: "Check that the disk or folder is available, then choose it again. Any saved scan stays available."
        }
    }
}
