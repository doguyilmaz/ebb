import Foundation

public struct SpotlightFolder: Sendable, Equatable, Identifiable {
    public let url: URL
    let device: UInt64
    let inode: UInt64
    public var id: String { "\(device):\(inode):"+url.path }
    public var name: String { url.lastPathComponent.isEmpty ? url.path : url.lastPathComponent }
}
