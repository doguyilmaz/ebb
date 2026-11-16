import Foundation

public struct DuplicatePreview: Sendable {
    public let png: Data
    public let detail: String
    public let pageCount: Int?
    public init(png: Data, detail: String, pageCount: Int? = nil) { self.png = png; self.detail = detail; self.pageCount = pageCount }
}
