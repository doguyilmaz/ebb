import Foundation

public enum BrewPackageOperation: Equatable, Sendable {
    case upgrade, pin, unpin, remove
}
