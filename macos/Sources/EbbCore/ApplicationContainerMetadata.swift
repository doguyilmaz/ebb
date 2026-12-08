import Foundation

/// A reported metadata association. Selection still depends on the inspection state.
public struct ApplicationContainerMetadata: Codable, Sendable, Equatable {
    public let identifier: String
    public let metadataPath: String
    public init(identifier: String, metadataPath: String) {
        self.identifier = identifier; self.metadataPath = metadataPath
    }
}
