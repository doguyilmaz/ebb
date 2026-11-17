import CoreGraphics

public struct DuplicatePreview: Sendable {
    public let image: CGImage
    public let detail: String
    public let pageCount: Int?
    public init(image: CGImage, detail: String, pageCount: Int? = nil) { self.image = image; self.detail = detail; self.pageCount = pageCount }
}
