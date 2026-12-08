import EbbCore

public protocol ImageCatalogClient: AnyObject, Sendable {
    func startImageCatalog(_ request: ImageCatalogRequest) async throws -> ImageCatalogState
    func imageCatalog(id: String) async throws -> ImageCatalogState
    func imageCatalogPage(id: String, offset: Int, limit: Int) async throws -> ImageCatalogPage
    func checkImageCatalog(id: String, paths: [String]) async throws -> ImageCatalogCheck
    func cancelImageCatalog(id: String) async throws -> ImageCatalogState
}
