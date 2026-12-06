import Foundation

public struct ApplicationPresenceRequest: Codable, Sendable, Equatable {
    public let id: String
    public let paths: [String]

    public init(id: String = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased(), paths: [String] = []) {
        self.id = id; self.paths = paths
    }
}
