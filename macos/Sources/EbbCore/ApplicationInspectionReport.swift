import Foundation

public struct ApplicationInspectionReport: Codable, Sendable, Equatable {
    public let application: ApplicationMetadata
    public let locations: [ApplicationInspectionLocation]
    public let complete: Bool
    public let issues: [ApplicationCatalogueIssue]

    public init(application: ApplicationMetadata, locations: [ApplicationInspectionLocation], complete: Bool, issues: [ApplicationCatalogueIssue] = []) {
        self.application = application; self.locations = locations; self.complete = complete; self.issues = issues
    }

    private enum CodingKeys: String, CodingKey { case application, locations, complete, issues }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        application = try c.decode(ApplicationMetadata.self, forKey: .application)
        locations = try decodeArray(ApplicationInspectionLocation.self, from: c, forKey: .locations)
        complete = try c.decode(Bool.self, forKey: .complete)
        issues = try decodeArray(ApplicationCatalogueIssue.self, from: c, forKey: .issues)
    }
}
