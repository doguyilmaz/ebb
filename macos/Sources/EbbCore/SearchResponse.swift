import Foundation

public struct SearchResponse: Decodable, Sendable, Equatable {
    public let items: [FileItem]

    private enum CodingKeys: String, CodingKey { case items }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        items = try decodeArray(FileItem.self, from: c, forKey: .items)
    }
}
