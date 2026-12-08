public struct AppReviewScope: Codable, Sendable, Equatable {
    public let name: String
    public let path: String
    public let bundleId: String?
    public let applicationMissing: Bool
    public let complete: Bool
    public let outside: [AppReviewLocation]
    public let otherInstallations: [ApplicationRelatedMatch]

    public init(name: String, path: String, bundleId: String? = nil, applicationMissing: Bool, complete: Bool,
                outside: [AppReviewLocation] = [], otherInstallations: [ApplicationRelatedMatch] = []) {
        self.name = name
        self.path = path
        self.bundleId = bundleId
        self.applicationMissing = applicationMissing
        self.complete = complete
        self.outside = outside
        self.otherInstallations = otherInstallations
    }

    private enum CodingKeys: String, CodingKey {
        case name, path, bundleId, applicationMissing, complete, outside, otherInstallations
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(name: try c.decode(String.self, forKey: .name), path: try c.decode(String.self, forKey: .path),
                  bundleId: try c.decodeIfPresent(String.self, forKey: .bundleId),
                  applicationMissing: try c.decode(Bool.self, forKey: .applicationMissing),
                  complete: try c.decode(Bool.self, forKey: .complete),
                  outside: try decodeArray(AppReviewLocation.self, from: c, forKey: .outside),
                  otherInstallations: try decodeArray(ApplicationRelatedMatch.self, from: c, forKey: .otherInstallations))
    }
}
