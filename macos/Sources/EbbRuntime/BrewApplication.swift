import Foundation

public struct BrewApplication: Identifiable, Equatable, Sendable {
    public let path: String
    public let resolvedPath: String
    public let bundleID: String?
    public let version: String?
    public let build: String?
    public let present: Bool
    let device: Int32?
    let inode: UInt64?
    let infoDigest: String?
    public var id: String { path }
    public var name: String { URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent }
    public func matches(_ running: BrewRunningApplication) -> Bool {
        if let bundleID, !bundleID.isEmpty, running.bundleID == bundleID { return true }
        for candidate in [running.path, running.executablePath].compactMap({ $0 }) {
            let normalized = URL(fileURLWithPath: candidate).standardizedFileURL.path
            if [path, resolvedPath].contains(where: { normalized == $0 || normalized.hasPrefix($0 + "/") }) { return true }
        }
        return false
    }
}
