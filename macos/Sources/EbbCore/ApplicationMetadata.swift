import Foundation

public struct ApplicationMetadata: Codable, Sendable, Equatable, Identifiable {
    public let name: String
    public let bundleId: String
    public let version: String?
    public let path: String
    public let executable: String?
    public let apple: Bool
    public let systemProtected: Bool?
    public let rootOwned: Bool
    public let requiresAuthorization: Bool
    public let metadataRevision: String?
    public var id: String { path }

    public init(name: String, bundleId: String, version: String? = nil, path: String, executable: String? = nil, apple: Bool = false, systemProtected: Bool? = nil, rootOwned: Bool = false, requiresAuthorization: Bool = false, metadataRevision: String? = nil) {
        self.name = name; self.bundleId = bundleId; self.version = version; self.path = path
        self.executable = executable; self.apple = apple; self.rootOwned = rootOwned; self.requiresAuthorization = requiresAuthorization
        self.systemProtected = systemProtected
        self.metadataRevision = metadataRevision
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.path.utf8.elementsEqual(rhs.path.utf8) && lhs.name == rhs.name && lhs.bundleId == rhs.bundleId &&
            lhs.version == rhs.version && lhs.executable == rhs.executable && lhs.apple == rhs.apple &&
            lhs.systemProtected == rhs.systemProtected && lhs.rootOwned == rhs.rootOwned &&
            lhs.requiresAuthorization == rhs.requiresAuthorization && lhs.metadataRevision == rhs.metadataRevision
    }

    private enum CodingKeys: String, CodingKey { case name, bundleId, version, path, executable, apple, systemProtected, rootOwned, requiresAuthorization, metadataRevision }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name); bundleId = try c.decode(String.self, forKey: .bundleId)
        version = try c.decodeIfPresent(String.self, forKey: .version); path = try c.decode(String.self, forKey: .path)
        executable = try c.decodeIfPresent(String.self, forKey: .executable); apple = try c.decode(Bool.self, forKey: .apple)
        systemProtected = try c.decodeIfPresent(Bool.self, forKey: .systemProtected); rootOwned = try c.decode(Bool.self, forKey: .rootOwned)
        requiresAuthorization = try c.decode(Bool.self, forKey: .requiresAuthorization)
        metadataRevision = try ApplicationRevisionDecoder.decode(from: c, key: .metadataRevision)
    }
}
