import Foundation

public struct BackgroundItem: Sendable, Equatable, Identifiable {
    public let path: String
    public let label: String
    public let executable: String?
    public let scope: BackgroundItemScope
    public let status: BackgroundItemStatus
    public var id: String { path }
    public var title: String {
        guard let executable else { return label }
        let url = URL(fileURLWithPath: executable)
        if let app = url.pathComponents.first(where: { ($0 as NSString).pathExtension.lowercased() == "app" }) {
            return (app as NSString).deletingPathExtension
        }
        return url.lastPathComponent.isEmpty ? label : url.lastPathComponent
    }
}
