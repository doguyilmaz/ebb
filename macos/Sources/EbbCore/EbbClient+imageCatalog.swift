import Foundation

extension EbbClient {
    public func startImageCatalog(_ request: ImageCatalogRequest) async throws -> ImageCatalogState {
        guard Self.validImageCatalogID(request.id) else { throw EbbClientError.invalidEndpoint }
        return try await post("/duplicates/images", body: request, timeout: 30)
    }

    public func imageCatalog(id: String) async throws -> ImageCatalogState {
        guard Self.validImageCatalogID(id) else { throw EbbClientError.invalidEndpoint }
        return try await get("/duplicates/images/" + id, timeout: 30)
    }

    public func imageCatalogPage(id: String, offset: Int, limit: Int = 256) async throws -> ImageCatalogPage {
        guard Self.validImageCatalogID(id), offset >= 0, (1...256).contains(limit) else { throw EbbClientError.invalidEndpoint }
        return try await get("/duplicates/images/" + id + "/entries?offset=\(offset)&limit=\(limit)", timeout: 30)
    }

    public func checkImageCatalog(id: String, paths: [String]) async throws -> ImageCatalogCheck {
        guard Self.validImageCatalogID(id), (1...513).contains(paths.count), Set(paths).count == paths.count else { throw EbbClientError.invalidEndpoint }
        return try await post("/duplicates/images/" + id + "/check", body: ImageCatalogCheckRequest(paths: paths), timeout: 30)
    }

    public func cancelImageCatalog(id: String) async throws -> ImageCatalogState {
        guard Self.validImageCatalogID(id) else { throw EbbClientError.invalidEndpoint }
        return try await delete("/duplicates/images/" + id, timeout: 150)
    }

    private static func validImageCatalogID(_ id: String) -> Bool {
        id.utf8.count == 32 && id.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }
}
