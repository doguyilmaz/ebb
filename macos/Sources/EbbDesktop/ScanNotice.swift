enum ScanNotice: Equatable {
    case operationBusy
    case serviceChanging
    case unconfirmed(ScanMode, root: String)
    case locationUnavailable(String?, failure: ScanLocationFailure? = nil)

    var unavailableLocation: String? {
        if case .locationUnavailable(let location, _) = self { return location }
        return nil
    }

    var locationFailure: ScanLocationFailure? {
        if case .locationUnavailable(_, let failure) = self { return failure }
        return nil
    }

    var contextLocation: String? {
        if case .unconfirmed(_, let root) = self { return root }
        return locationFailure == nil ? nil : unavailableLocation
    }

    var needsLocationChoice: Bool {
        if case .locationUnavailable = self { return true }
        return false
    }

    var title: String {
        switch self {
        case .operationBusy: "Another task is running"
        case .serviceChanging: "Updating background service"
        case .unconfirmed(let mode, _): mode == .full ? "Full scan unconfirmed" : "Change check unconfirmed"
        case .locationUnavailable(_, let failure): failure?.title ?? "Scan location unavailable"
        }
    }
    var summary: String {
        switch self {
        case .operationBusy, .serviceChanging: title + " · try again shortly"
        case .unconfirmed: title
        case .locationUnavailable(_, let failure): failure?.title ?? title + " · choose again"
        }
    }
    var detail: String {
        switch self {
        case .operationBusy: "ebb is finishing another disk operation. Your previous results are still available. Try Scan again when it finishes."
        case .serviceChanging: "Your saved results stay available while ebb changes its background service. Try Scan again when it finishes."
        case .unconfirmed: "ebb received no new result for this location. Any results on screen are from an earlier scan. Try again."
        case .locationUnavailable(_, let failure):
            failure?.advice ?? "Check that the disk or folder is available, then choose it again. Any saved scan stays available."
        }
    }
}
