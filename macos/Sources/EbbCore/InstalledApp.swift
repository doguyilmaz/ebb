import Foundation

public struct InstalledApp: Codable, Sendable, Equatable, Identifiable {
    public let name: String
    public let bundleId: String
    public let version: String?
    public let path: String
    public let bytes: UInt64
    public let alloc: UInt64
    public let apple: Bool
    public let rootOwned: Bool
    public let requiresAuthorization: Bool
    public let executable: String
    public let leftovers: [Target]
    public let leftoverBytes: UInt64
    public let protection: String?
    public var cleanupProtection: CleanupProtection? { CleanupProtection(cloud: false, rule: protection) }
    public let sharedPaths: [String]

    public var id: String { path }

    public init(name: String, bundleId: String, version: String? = nil, path: String, bytes: UInt64, alloc: UInt64, apple: Bool, rootOwned: Bool, executable: String, leftovers: [Target] = [], leftoverBytes: UInt64 = 0, sharedPaths: [String] = [], requiresAuthorization: Bool? = nil, protection: String? = nil) {
        self.name = name
        self.bundleId = bundleId
        self.version = version
        self.path = path
        self.bytes = bytes
        self.alloc = alloc
        self.apple = apple
        self.rootOwned = rootOwned
        self.requiresAuthorization = requiresAuthorization ?? rootOwned
        self.executable = executable
        self.leftovers = leftovers
        self.leftoverBytes = leftoverBytes
        self.protection = protection
        self.sharedPaths = sharedPaths
    }

    public static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.path.utf8.elementsEqual(rhs.path.utf8) && lhs.name == rhs.name && lhs.bundleId == rhs.bundleId &&
            lhs.version == rhs.version && lhs.bytes == rhs.bytes && lhs.alloc == rhs.alloc &&
            lhs.apple == rhs.apple && lhs.rootOwned == rhs.rootOwned &&
            lhs.requiresAuthorization == rhs.requiresAuthorization && lhs.executable == rhs.executable &&
            lhs.leftoverBytes == rhs.leftoverBytes && lhs.protection == rhs.protection &&
            lhs.sharedPaths.elementsEqual(rhs.sharedPaths) { $0.utf8.elementsEqual($1.utf8) } &&
            lhs.leftovers.elementsEqual(rhs.leftovers) { $0 == $1 && $0.path.utf8.elementsEqual($1.path.utf8) }
    }

    private enum CodingKeys: String, CodingKey { case name, bundleId, version, path, bytes, alloc, apple, rootOwned, requiresAuthorization, executable, leftovers, leftoverBytes, sharedPaths, protection }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        bundleId = try c.decode(String.self, forKey: .bundleId)
        version = try c.decodeIfPresent(String.self, forKey: .version)
        path = try c.decode(String.self, forKey: .path)
        bytes = try c.decode(UInt64.self, forKey: .bytes)
        alloc = try c.decode(UInt64.self, forKey: .alloc)
        apple = try c.decode(Bool.self, forKey: .apple)
        rootOwned = try c.decode(Bool.self, forKey: .rootOwned)
        requiresAuthorization = try c.decodeIfPresent(Bool.self, forKey: .requiresAuthorization) ?? rootOwned
        executable = try c.decode(String.self, forKey: .executable)
        leftovers = try decodeArray(Target.self, from: c, forKey: .leftovers)
        leftoverBytes = try c.decode(UInt64.self, forKey: .leftoverBytes)
        protection = try c.decodeIfPresent(String.self, forKey: .protection)
        sharedPaths = try decodeArray(String.self, from: c, forKey: .sharedPaths)
    }
}
