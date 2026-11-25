public struct ApplicationEmbeddedComponents: Codable, Sendable, Equatable {
    public struct Item: Codable, Sendable, Equatable, Identifiable {
        public let name: String
        public let bundleId: String
        public let path: String
        public let kind: String

        public var id: String { path }

        public init(name: String, bundleId: String, path: String, kind: String) {
            self.name = name
            self.bundleId = bundleId
            self.path = path
            self.kind = kind
        }
    }

    public let items: [Item]
    public let complete: Bool
    public let issues: [ApplicationCatalogueIssue]

    public init(items: [Item], complete: Bool, issues: [ApplicationCatalogueIssue] = []) {
        self.items = items
        self.complete = complete
        self.issues = issues
    }

    private enum CodingKeys: String, CodingKey { case items, complete, issues }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        items = try decodeArray(Item.self, from: c, forKey: .items)
        complete = try c.decode(Bool.self, forKey: .complete)
        issues = try decodeArray(ApplicationCatalogueIssue.self, from: c, forKey: .issues)
        guard items.count <= 128, issues.count <= 160,
              items.allSatisfy({ $0.name.utf8.count <= 1024 && $0.bundleId.utf8.count <= 255 &&
                  $0.path.hasPrefix("/") && $0.path.utf8.count <= 4096 && $0.kind.utf8.count <= 32 }),
              issues.allSatisfy({ $0.path.utf8.count <= 4096 && $0.message.utf8.count <= 1024 }) else {
            throw DecodingError.dataCorrupted(.init(codingPath: c.codingPath, debugDescription: "Component metadata exceeds its report limits"))
        }
    }
}
