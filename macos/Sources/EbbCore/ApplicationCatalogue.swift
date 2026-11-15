import Foundation

public struct ApplicationCatalogue: Codable, Sendable, Equatable {
    public let apps: [ApplicationMetadata]
    public let locations: [String]
    public let complete: Bool
    public let issues: [ApplicationCatalogueIssue]
    public let revision: String?

    public init(apps: [ApplicationMetadata], locations: [String] = [], complete: Bool, issues: [ApplicationCatalogueIssue] = [], revision: String? = nil) {
        self.apps = apps; self.locations = locations; self.complete = complete; self.issues = issues
        self.revision = revision
    }

    private enum CodingKeys: String, CodingKey { case apps, locations, complete, issues, revision }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        apps = try decodeArray(ApplicationMetadata.self, from: c, forKey: .apps)
        locations = try decodeArray(String.self, from: c, forKey: .locations)
        complete = try c.decode(Bool.self, forKey: .complete)
        issues = try decodeArray(ApplicationCatalogueIssue.self, from: c, forKey: .issues)
        revision = try ApplicationRevisionDecoder.decode(from: c, key: .revision)
    }
}
