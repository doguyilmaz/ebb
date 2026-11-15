import EbbRuntime
import Foundation

@MainActor
protocol BrewPackageListing: AnyObject {
    var listing: [BrewPackage] { get }
    var selected: BrewPackage? { get }
    var selectedID: String? { get set }
    var listContext: UUID { get }
    var position: CGFloat { get set }
}
