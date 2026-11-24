import EbbCore

enum AppInspectionPhase {
    case idle
    case checking(ApplicationMetadata)
    case refreshing(AppInspectionReady)
    case cancelling(ApplicationMetadata)
    case ready(AppInspectionReady)
    case expired(AppInspectionReady)
    case refreshFailed(AppInspectionReady, String)
    case failed(ApplicationMetadata, String)

    var isBusy: Bool {
        switch self { case .checking, .refreshing, .cancelling: true; default: false }
    }
    var path: String? {
        switch self {
        case .idle: nil
        case .checking(let app), .cancelling(let app), .failed(let app, _): app.path
        case .ready(let value), .refreshing(let value), .expired(let value), .refreshFailed(let value, _): value.report.application.path
        }
    }
    var ready: AppInspectionReady? { if case .ready(let value) = self { value } else { nil } }
    var displayed: AppInspectionReady? {
        switch self { case .ready(let value), .refreshing(let value), .expired(let value), .refreshFailed(let value, _): value; default: nil }
    }
}
