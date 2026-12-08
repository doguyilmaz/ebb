import Foundation

/// Reads only the shape needed for review. Other artifact values remain Homebrew's responsibility.
struct BrewCaskArtifact: Decodable {
    let kinds: [String]
    let applicationPath: String?
    let hasUnresolvedApplication: Bool
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: BrewJSONKey.self)
        kinds = values.allKeys.map(\.stringValue).filter { $0 != "target" }.sorted()
        let app = values.contains(BrewJSONKey("app"))
        let target = try? values.decode(String.self, forKey: BrewJSONKey("target"))
        if app, let target, target.hasPrefix("/"), !target.contains("\0"), URL(fileURLWithPath: target).pathExtension.lowercased() == "app" {
            applicationPath = URL(fileURLWithPath: target).standardizedFileURL.path
            hasUnresolvedApplication = false
        } else { applicationPath = nil; hasUnresolvedApplication = app }
    }
}
