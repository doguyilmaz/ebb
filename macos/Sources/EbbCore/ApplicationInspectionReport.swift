import Foundation

public struct ApplicationInspectionReport: Codable, Sendable, Equatable {
    public let signature: ApplicationSignature?
    public let application: ApplicationMetadata
    public private(set) var locations: [ApplicationInspectionLocation]
    public let complete: Bool
    public let issues: [ApplicationCatalogueIssue]
    public let catalogueRevision: String?
    public let applicationMissing: Bool
    public let components: ApplicationEmbeddedComponents?
    public let steamShortcut: ApplicationSteamShortcut?
    public let otherInstallations: [ApplicationRelatedMatch]

    public init(application: ApplicationMetadata, locations: [ApplicationInspectionLocation], complete: Bool, issues: [ApplicationCatalogueIssue] = [], signature: ApplicationSignature? = nil, catalogueRevision: String? = nil, applicationMissing: Bool = false, components: ApplicationEmbeddedComponents? = nil, steamShortcut: ApplicationSteamShortcut? = nil, otherInstallations: [ApplicationRelatedMatch] = []) {
        self.signature = signature; self.application = application; self.locations = locations; self.complete = complete; self.issues = issues
        self.catalogueRevision = catalogueRevision
        self.applicationMissing = applicationMissing
        self.components = components
        self.steamShortcut = steamShortcut
        self.otherInstallations = otherInstallations
    }

    /// File selections use Swift string sets. Preserve every observation for
    /// reading, but keep locations that cannot be individually addressed out of a draft.
    public func forRemovalReview() -> Self {
        var seen = Set<String>()
        var ambiguous = Set<String>()
        for location in locations {
            if !seen.insert(location.path).inserted { ambiguous.insert(location.path) }
        }
        var review = self
        for (index, location) in locations.enumerated() where location.canSelectForRemoval {
            if ambiguous.contains(location.path) {
                review.locations[index].reason = "This check lists more than one file at this displayed path. These files stay on your Mac."
            } else if location.role == "application" && !application.path.utf8.elementsEqual(location.path.utf8) {
                review.locations[index].reason = "The bundle location differs from the app you selected."
            }
        }
        return review
    }

    private enum CodingKeys: String, CodingKey {
        case application, locations, complete, issues, signature, catalogueRevision, applicationMissing, components, steamShortcut, otherInstallations
    }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        signature = try c.decodeIfPresent(ApplicationSignature.self, forKey: .signature)
        application = try c.decode(ApplicationMetadata.self, forKey: .application)
        locations = try decodeArray(ApplicationInspectionLocation.self, from: c, forKey: .locations)
        complete = try c.decode(Bool.self, forKey: .complete)
        issues = try decodeArray(ApplicationCatalogueIssue.self, from: c, forKey: .issues)
        catalogueRevision = try ApplicationRevisionDecoder.decode(from: c, key: .catalogueRevision)
        applicationMissing = try c.decodeIfPresent(Bool.self, forKey: .applicationMissing) ?? false
        components = try c.decodeIfPresent(ApplicationEmbeddedComponents.self, forKey: .components)
        steamShortcut = try c.decodeIfPresent(ApplicationSteamShortcut.self, forKey: .steamShortcut)
        otherInstallations = try decodeArray(ApplicationRelatedMatch.self, from: c, forKey: .otherInstallations)
    }
}
