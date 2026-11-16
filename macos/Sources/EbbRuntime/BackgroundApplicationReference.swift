import Foundation

/// An observed configuration reference, never ownership or removal/control authority.
public struct BackgroundApplicationReference: Sendable, Equatable, Hashable {
    public let applicationPath: String
    public let source: BackgroundReferenceSource
    public let declaredIdentifier: String?

    init(applicationPath: String, source: BackgroundReferenceSource, declaredIdentifier: String? = nil) {
        self.applicationPath = applicationPath
        self.source = source
        self.declaredIdentifier = declaredIdentifier
    }
}
