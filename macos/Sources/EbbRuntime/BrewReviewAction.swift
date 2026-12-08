import Foundation

public enum BrewReviewAction: Equatable, Sendable {
    case refreshCatalog
    case upgrade(BrewPackage)
    case pin(BrewPackage)
    case unpin(BrewPackage)
    case remove(BrewPackage, BrewRemovalAssessment)

    public var package: BrewPackage? {
        switch self {
        case .refreshCatalog: nil
        case .upgrade(let value), .pin(let value), .unpin(let value), .remove(let value, _): value
        }
    }
    public var operation: BrewPackageOperation? {
        switch self {
        case .refreshCatalog: nil
        case .upgrade: .upgrade
        case .pin: .pin
        case .unpin: .unpin
        case .remove: .remove
        }
    }
    public var canPerform: Bool {
        if case .remove(_, .blocked) = self { return false }
        return true
    }
}
