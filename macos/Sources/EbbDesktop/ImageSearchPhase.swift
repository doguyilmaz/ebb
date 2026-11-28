import EbbCore
import EbbRuntime

enum ImageSearchPhase {
    case idle
    case discovering(ImageCatalogRequest, snapshot: ImageCatalogState?, previous: ImageCatalogComparisonResult?)
    case comparing(ImageCatalogComparisonProgress, previous: ImageCatalogComparisonResult?)
    case cancelling(ImageCatalogComparisonResult?)
    case ready(ImageCatalogComparisonResult)
    case expired(ImageCatalogComparisonResult)
    case stopped(ImageCatalogComparisonResult?)
    case disconnected(ImageCatalogComparisonResult?, folder: String)
    case failed(ImageCatalogComparisonResult?, String)

    var isBusy: Bool {
        switch self { case .discovering, .comparing, .cancelling: true; default: false }
    }
    var displayed: ImageCatalogComparisonResult? {
        switch self {
        case .ready(let result), .expired(let result): result
        case .discovering(_, _, let previous), .comparing(_, let previous), .cancelling(let previous), .stopped(let previous), .disconnected(let previous, _), .failed(let previous, _): previous
        case .idle: nil
        }
    }
}
