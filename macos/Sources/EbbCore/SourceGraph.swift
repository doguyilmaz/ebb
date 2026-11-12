import Foundation

public struct SourceGraph: Decodable, Sendable, Equatable {
    public let nodes: [SourceNode]
    public let links: [SourceLink]
    public let total: UInt64
    private enum CodingKeys: String, CodingKey { case nodes, links, total }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        nodes = try decodeArray(SourceNode.self, from: c, forKey: .nodes)
        links = try decodeArray(SourceLink.self, from: c, forKey: .links)
        total = try c.decode(UInt64.self, forKey: .total)
    }
}
