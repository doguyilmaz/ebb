import EbbRuntime
import Foundation

/// Package IDs include the recipe kind and its fully qualified Homebrew token.
struct BrewPackageRows {
    let packages: [BrewPackage]
    private let offsets: [String: Int]?

    init(_ packages: [BrewPackage] = []) {
        self.packages = packages
        // Small lists can find their selection without allocating a dictionary.
        offsets = packages.count > 64
            ? Dictionary(uniqueKeysWithValues: packages.enumerated().lazy.map { ($0.element.id, $0.offset) })
            : nil
    }

    func index(of id: String) -> Int? {
        if let offsets { return offsets[id] }
        return packages.firstIndex { $0.id == id }
    }

    subscript(id: String) -> BrewPackage? { index(of: id).map { packages[$0] } }
}

@MainActor
protocol BrewPackageListing: AnyObject {
    var visiblePackages: BrewPackageRows { get }
    var selected: BrewPackage? { get }
    var selectedID: String? { get set }
    var listContext: UUID { get }
    var position: CGFloat { get set }
}

extension BrewPackageListing {
    var listing: [BrewPackage] { visiblePackages.packages }
}
