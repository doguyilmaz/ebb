import Foundation

public struct PlanRequest: Codable, Sendable, Equatable {
    public let findingIds: [String]
    public let findingScanId: String?
    public let paths: [String]
    public let pathScanId: String?
    public let preset: String?
    public let app: String?
    public let appPaths: [String]?
    public let appInspection: String?
    public let folderSearch: String?
    public let source: String?
    public let duplicates: DuplicateSelection?

    public init(findingIds: [String] = [], findingScanId: String? = nil, paths: [String] = [], pathScanId: String? = nil, preset: String? = nil, app: String? = nil, appPaths: [String]? = nil, appInspection: String? = nil, folderSearch: String? = nil, source: String? = nil, duplicates: DuplicateSelection? = nil) {
        self.findingIds = findingIds
        self.findingScanId = findingScanId
        self.paths = paths
        self.pathScanId = pathScanId
        self.preset = preset
        self.app = app
        self.appPaths = appPaths
        self.appInspection = appInspection
        self.folderSearch = folderSearch
        self.source = source
        self.duplicates = duplicates
    }

    private enum CodingKeys: String, CodingKey { case findingIds, findingScanId, paths, pathScanId, preset, app, appPaths, appInspection, folderSearch, source, duplicates }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        if !findingIds.isEmpty { try c.encode(findingIds, forKey: .findingIds) }
        try c.encodeIfPresent(findingScanId, forKey: .findingScanId)
        if !paths.isEmpty { try c.encode(paths, forKey: .paths) }
        try c.encodeIfPresent(pathScanId, forKey: .pathScanId)
        try c.encodeIfPresent(preset, forKey: .preset)
        try c.encodeIfPresent(app, forKey: .app)
        try c.encodeIfPresent(appPaths, forKey: .appPaths)
        try c.encodeIfPresent(appInspection, forKey: .appInspection)
        try c.encodeIfPresent(folderSearch, forKey: .folderSearch)
        try c.encodeIfPresent(source, forKey: .source)
        try c.encodeIfPresent(duplicates, forKey: .duplicates)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        findingIds = try decodeArray(String.self, from: c, forKey: .findingIds)
        findingScanId = try c.decodeIfPresent(String.self, forKey: .findingScanId)
        paths = try decodeArray(String.self, from: c, forKey: .paths)
        pathScanId = try c.decodeIfPresent(String.self, forKey: .pathScanId)
        preset = try c.decodeIfPresent(String.self, forKey: .preset)
        app = try c.decodeIfPresent(String.self, forKey: .app)
        appPaths = try c.decodeIfPresent([String].self, forKey: .appPaths)
        appInspection = try c.decodeIfPresent(String.self, forKey: .appInspection)
        folderSearch = try c.decodeIfPresent(String.self, forKey: .folderSearch)
        source = try c.decodeIfPresent(String.self, forKey: .source)
        duplicates = try c.decodeIfPresent(DuplicateSelection.self, forKey: .duplicates)
    }
}
