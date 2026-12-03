import Foundation

public struct Plan: Codable, Sendable, Equatable, Identifiable {
    public struct ScanLocation: Codable, Sendable, Equatable {
        public let path: String
        public let identity: String

        public init(path: String, identity: String) {
            self.path = path
            self.identity = identity
        }
    }

    public let id: String
    public let created: String
    public let expires: String
    public let source: String
    public let items: [PlanItem]
    public let bytes: UInt64
    public let needsApproval: Bool
    public let approved: Bool
    public let duplicateKeepPaths: [String]
    public let duplicateResultTime: String?
    public let appReview: AppReviewScope?
    public let scanLocation: ScanLocation?
    public let folderLocation: String?

    /// Exact recorded paths, including distinct filesystem spellings that display alike.
    public var recordedDuplicateKeeperPaths: [String]? {
        guard !duplicateKeepPaths.isEmpty, !items.isEmpty else { return nil }
        let retained = Set(duplicateKeepPaths.map { Data($0.utf8) })
        var keys = Set<Data>()
        var paths: [String] = []
        for item in items {
            guard let path = item.duplicateKeeperPath, path.hasPrefix("/") else { return nil }
            let key = Data(path.utf8)
            guard retained.contains(key) else { return nil }
            if keys.insert(key).inserted { paths.append(path) }
        }
        return items.contains { keys.contains(Data($0.path.utf8)) } ? nil : paths
    }

    /// The string-set representation is available when it can express the same membership.
    public var recordedDuplicateKeepers: Set<String>? {
        guard let paths = recordedDuplicateKeeperPaths else { return nil }
        let keepers = Set(paths)
        guard keepers.count == paths.count else { return nil }
        let exact = Set(paths.map { Data($0.utf8) })
        guard !duplicateKeepPaths.contains(where: { keepers.contains($0) && !exact.contains(Data($0.utf8)) }),
              keepers.isDisjoint(with: items.lazy.map(\.path)) else { return nil }
        return keepers
    }

    public init(id: String, created: String, expires: String, source: String, items: [PlanItem] = [], bytes: UInt64 = 0,
                needsApproval: Bool = false, approved: Bool = false, duplicateKeepPaths: [String] = [], appReview: AppReviewScope? = nil,
                scanLocation: ScanLocation? = nil, folderLocation: String? = nil, duplicateResultTime: String? = nil) {
        self.id = id
        self.created = created
        self.expires = expires
        self.source = source
        self.items = items
        self.bytes = bytes
        self.needsApproval = needsApproval
        self.approved = approved
        self.duplicateKeepPaths = duplicateKeepPaths
        self.duplicateResultTime = duplicateResultTime
        self.appReview = appReview
        self.scanLocation = scanLocation
        self.folderLocation = folderLocation
    }

    private enum CodingKeys: String, CodingKey { case id, created, expires, source, items, bytes, needsApproval, approved, duplicateKeepPaths, duplicateResultTime, appReview, scanLocation, folderLocation }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        created = try c.decode(String.self, forKey: .created)
        expires = try c.decode(String.self, forKey: .expires)
        source = try c.decode(String.self, forKey: .source)
        items = try decodeArray(PlanItem.self, from: c, forKey: .items)
        bytes = try c.decode(UInt64.self, forKey: .bytes)
        needsApproval = try c.decodeIfPresent(Bool.self, forKey: .needsApproval) ?? false
        approved = try c.decodeIfPresent(Bool.self, forKey: .approved) ?? false
        duplicateKeepPaths = try decodeArray(String.self, from: c, forKey: .duplicateKeepPaths)
        duplicateResultTime = try c.decodeIfPresent(String.self, forKey: .duplicateResultTime)
        appReview = try c.decodeIfPresent(AppReviewScope.self, forKey: .appReview)
        scanLocation = try c.decodeIfPresent(ScanLocation.self, forKey: .scanLocation)
        folderLocation = try c.decodeIfPresent(String.self, forKey: .folderLocation)
    }
}
