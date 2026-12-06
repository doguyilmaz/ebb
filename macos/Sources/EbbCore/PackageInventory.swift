import Foundation

public struct PackageInventory: Decodable, Sendable, Equatable {
    public let projects: Int
    public let nodeModules: UInt64
    public let packages: [ProjectPackage]
    public let cache: [CachedPackage]
    public let cacheBytes: UInt64
    private enum CodingKeys: String, CodingKey { case projects, nodeModules, packages, cache, cacheBytes }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        projects = try c.decode(Int.self, forKey: .projects)
        nodeModules = try c.decode(UInt64.self, forKey: .nodeModules)
        packages = try decodeArray(ProjectPackage.self, from: c, forKey: .packages)
        cache = try decodeArray(CachedPackage.self, from: c, forKey: .cache)
        cacheBytes = try c.decode(UInt64.self, forKey: .cacheBytes)
    }
}
