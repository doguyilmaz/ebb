import Foundation

public enum BrewRemovalAssessment: Equatable, Sendable {
    case blocked(dependents: [String])
    case ready(preview: String)
}
