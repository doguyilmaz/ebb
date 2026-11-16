import Foundation

public struct DuplicatePreview: Sendable {
    public let png: Data
    public let detail: String
    public init(png: Data, detail: String) { self.png = png; self.detail = detail }
}
