import Foundation

public struct PathExplanation: Decodable, Sendable, Equatable {
    public let item: FileItem
    public let findings: [FindingView]
    public let biggest: [FileItem]

    public init(item: FileItem, findings: [FindingView] = [], biggest: [FileItem] = []) {
        self.item = item
        self.findings = findings
        self.biggest = biggest
    }

    private enum CodingKeys: String, CodingKey { case item, findings, biggest }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        item = try c.decode(FileItem.self, forKey: .item)
        findings = try decodeArray(FindingView.self, from: c, forKey: .findings)
        biggest = try decodeArray(FileItem.self, from: c, forKey: .biggest)
    }
}
