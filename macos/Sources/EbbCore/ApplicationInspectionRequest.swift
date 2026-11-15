import Foundation

public struct ApplicationInspectionRequest: Codable, Sendable, Equatable {
    public let id: String
    public let path: String
    public let paths: [String]

    public init(id: String = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased(), path: String, paths: [String] = []) {
        self.id = id; self.path = path; self.paths = paths
    }
}
