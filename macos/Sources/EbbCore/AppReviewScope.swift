public struct AppReviewScope: Codable, Sendable, Equatable {
    public let name: String
    public let path: String
    public let applicationMissing: Bool
    public let complete: Bool
    public let outside: [AppReviewLocation]

    public init(name: String, path: String, applicationMissing: Bool, complete: Bool, outside: [AppReviewLocation] = []) {
        self.name = name
        self.path = path
        self.applicationMissing = applicationMissing
        self.complete = complete
        self.outside = outside
    }

    private enum CodingKeys: String, CodingKey { case name, path, applicationMissing, complete, outside }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(name: try c.decode(String.self, forKey: .name), path: try c.decode(String.self, forKey: .path),
                  applicationMissing: try c.decode(Bool.self, forKey: .applicationMissing),
                  complete: try c.decode(Bool.self, forKey: .complete),
                  outside: try decodeArray(AppReviewLocation.self, from: c, forKey: .outside))
    }
}
