import Foundation

public struct AgeDistribution: Decodable, Sendable, Equatable {
    public let path: String
    public let buckets: [AgeBucket]
    private enum CodingKeys: String, CodingKey { case path, buckets }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        path = try c.decode(String.self, forKey: .path)
        buckets = try decodeArray(AgeBucket.self, from: c, forKey: .buckets)
    }
}
