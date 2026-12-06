import EbbCore
import Foundation

enum AppInspectionPhase {
    enum StopConfirmation {
        case confirmed, unconfirmed

        var message: String? {
            switch self {
            case .confirmed: nil
            case .unconfirmed: "The service hasn’t confirmed that the check stopped. Check again to retry, or reconnect."
            }
        }

        func title(hasEarlierCheck: Bool) -> String {
            switch self {
            case .confirmed: hasEarlierCheck ? "Check stopped · earlier results" : "Check stopped"
            case .unconfirmed: hasEarlierCheck ? "Stop unconfirmed · earlier results" : "Stop unconfirmed"
            }
        }
    }

    case idle
    case checking(ApplicationMetadata)
    case refreshing(AppInspectionReady)
    case cancelling(ApplicationMetadata, previous: AppInspectionReady?)
    case stopped(ApplicationMetadata, previous: AppInspectionReady?, StopConfirmation)
    case ready(AppInspectionReady)
    case expired(AppInspectionReady)
    case refreshFailed(AppInspectionReady, String)
    case failed(ApplicationMetadata, String)
    case catalogueChanged(ApplicationMetadata)

    var isBusy: Bool {
        switch self { case .checking, .refreshing, .cancelling: true; default: false }
    }
    var canStop: Bool {
        switch self { case .checking, .refreshing: true; default: false }
    }
    var allowsAutomaticCheck: Bool {
        switch self { case .idle, .expired, .refreshFailed, .failed: true; default: false }
    }
    var application: ApplicationMetadata? {
        switch self {
        case .idle: nil
        case .checking(let app), .cancelling(let app, _), .stopped(let app, _, _), .failed(let app, _), .catalogueChanged(let app): app
        case .ready(let value), .refreshing(let value), .expired(let value), .refreshFailed(let value, _): value.report.application
        }
    }
    var path: String? { application?.path }
    // A menu or row action can run before the expiry task delivers its update.
    func asOf(_ now: Date) -> Self {
        if case .ready(let value) = self, value.expires <= now { return .expired(value) }
        return self
    }
    var ready: AppInspectionReady? { if case .ready(let value) = asOf(.now) { value } else { nil } }
    var displayed: AppInspectionReady? {
        switch self {
        case .ready(let value), .refreshing(let value), .expired(let value), .refreshFailed(let value, _): value
        case .cancelling(_, let previous), .stopped(_, let previous, _): previous
        default: nil
        }
    }
    var failureDetails: String? {
        switch self {
        case .refreshFailed(_, let message): message
        case .stopped(_, _, let confirmation): confirmation.message
        default: nil
        }
    }
}
