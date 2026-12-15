import Foundation

public struct SearchResponse: Decodable, Sendable, Equatable {
    public let items: [FileItem]
    public let scanId: String?

    private enum CodingKeys: String, CodingKey { case items, scanId }

    init(items: [FileItem], scanId: String?) {
        self.items = items
        self.scanId = scanId
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        items = try decodeArray(FileItem.self, from: c, forKey: .items)
        scanId = try c.decodeIfPresent(String.self, forKey: .scanId)
    }
}
