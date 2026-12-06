import EbbCore
import Foundation

struct LiveAppInventoryDocument: Encodable {
    let exportedAt: Date
    let catalogue: ApplicationCatalogue
    let inspectedApplication: ApplicationInspection?
}
