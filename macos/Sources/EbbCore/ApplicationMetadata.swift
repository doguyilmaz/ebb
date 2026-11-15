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
    public var id: String { path }

    public init(name: String, bundleId: String, version: String? = nil, path: String, executable: String? = nil, apple: Bool = false, systemProtected: Bool? = nil, rootOwned: Bool = false, requiresAuthorization: Bool = false) {
        self.name = name; self.bundleId = bundleId; self.version = version; self.path = path
        self.executable = executable; self.apple = apple; self.rootOwned = rootOwned; self.requiresAuthorization = requiresAuthorization
        self.systemProtected = systemProtected
    }
}
