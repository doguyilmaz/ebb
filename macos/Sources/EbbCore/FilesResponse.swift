import Foundation

public struct FilesResponse: Decodable, Sendable, Equatable {
    public let path: String
    public let items: [FileItem]
    private enum CodingKeys: String, CodingKey { case path, items }
    init(path: String, items: [FileItem]) {
        self.path = path
        self.items = items
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        path = try c.decode(String.self, forKey: .path)
        items = try decodeArray(FileItem.self, from: c, forKey: .items)
    }
}
