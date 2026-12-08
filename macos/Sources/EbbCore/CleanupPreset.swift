import Foundation

public struct CleanupPreset: Decodable, Sendable, Equatable, Identifiable {
    public let id: String
    public let title: String
    public let maxSafety: String
    public let bytes: UInt64
}
