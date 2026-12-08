import Foundation

public struct OperationPageResponse: Codable, Sendable, Equatable {
    public let ops: [Operation]
    public let nextCursor: String?
    public let source: String
    public init(ops: [Operation] = [], nextCursor: String? = nil, source: String = "") {
        self.ops = ops; self.nextCursor = nextCursor; self.source = source
    }
    private enum CodingKeys: String, CodingKey { case ops, nextCursor, source }
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        ops = try decodeArray(Operation.self, from: values, forKey: .ops)
        nextCursor = try values.decodeIfPresent(String.self, forKey: .nextCursor)
        source = try values.decodeIfPresent(String.self, forKey: .source) ?? ""
    }
}
