public struct ApplicationEmbeddedComponents: Codable, Sendable, Equatable {
    public struct Item: Codable, Sendable, Equatable, Identifiable {
        public let name: String
        public let bundleId: String
        public let path: String
        public let kind: String
        public let parentPath: String?

        public var id: String { path }

        public init(name: String, bundleId: String, path: String, kind: String, parentPath: String? = nil) {
            self.name = name
            self.bundleId = bundleId
            self.path = path
            self.kind = kind
            self.parentPath = parentPath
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
              items.allSatisfy({ item in
                  item.name.utf8.count <= 1024 && item.bundleId.utf8.count <= 255 &&
                  item.path.hasPrefix("/") && item.path.utf8.count <= 4096 && item.kind.utf8.count <= 32 &&
                  (item.parentPath.map { $0.hasPrefix("/") && $0.utf8.count <= 4096 && item.path.hasPrefix($0 + "/") } ?? true)
              }),
              issues.allSatisfy({ $0.path.utf8.count <= 4096 && $0.message.utf8.count <= 1024 }) else {
            throw DecodingError.dataCorrupted(.init(codingPath: c.codingPath, debugDescription: "Component metadata exceeds its report limits"))
        }
    }
}
