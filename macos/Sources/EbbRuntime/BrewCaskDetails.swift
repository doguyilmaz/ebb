import Foundation

public struct BrewCaskDetails: Equatable, Sendable {
    public let applicationPaths: [String]
    public let locationsComplete: Bool
    public let artifactKinds: [String]
    public let bundleVersion: String?
    public let bundleBuild: String?
    public let sha256: String?
    public let notes: String?
    public var hasChecksum: Bool { sha256?.count == 64 && sha256?.allSatisfy { $0.isASCII && $0.isHexDigit } == true }
    public var usesInstaller: Bool { artifactKinds.contains("pkg") || artifactKinds.contains("installer") }
    public var usesScripts: Bool { artifactKinds.contains(where: { $0.contains("flight") || $0.contains("script") || $0.contains("steps") }) }
}
