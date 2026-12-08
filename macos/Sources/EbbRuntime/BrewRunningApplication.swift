import Foundation

public struct BrewRunningApplication: Sendable, Equatable {
    public let path: String?
    public let executablePath: String?
    public let bundleID: String?
    public let name: String
    public init(path: String?, executablePath: String? = nil, bundleID: String?, name: String) {
        self.path = path; self.executablePath = executablePath; self.bundleID = bundleID; self.name = name
    }
}
