import Foundation

public struct DiskSlice: Decodable, Sendable, Equatable {
    public let path: String
    public let root: DiskNode?
}
