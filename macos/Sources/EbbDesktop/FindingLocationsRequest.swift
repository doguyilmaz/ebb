import EbbCore

struct FindingLocationsRequest: Equatable, Sendable {
    let findingID: String
    let targets: [Target]
    let query: String
    let byName: Bool
    var scope: FindingLocationsScope = .all
    var retry = 0
}
