import Foundation

public struct WebAccess: Decodable, Sendable, Equatable {
    public let allowed: [String]
    public let paired: [String]
    private enum CodingKeys: String, CodingKey { case allowed, paired }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        allowed = try decodeArray(String.self, from: c, forKey: .allowed)
        paired = try decodeArray(String.self, from: c, forKey: .paired)
    }
}
