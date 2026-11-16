import Foundation

extension EbbClient {
    public func startFolderDuplicates(_ request: FolderDuplicatesRequest) async throws -> FolderDuplicatesState {
        guard Self.validFolderSearchID(request.id) else { throw EbbClientError.invalidEndpoint }
        return try await post("/duplicates/folders", body: request, timeout: 30)
    }

    public func folderDuplicates(id: String) async throws -> FolderDuplicatesState {
        guard Self.validFolderSearchID(id) else { throw EbbClientError.invalidEndpoint }
        return try await get("/duplicates/folders/" + id, timeout: 30)
    }

    public func cancelFolderDuplicates(id: String) async throws -> FolderDuplicatesState {
        guard Self.validFolderSearchID(id) else { throw EbbClientError.invalidEndpoint }
        return try await delete("/duplicates/folders/" + id, timeout: 150)
    }

    private static func validFolderSearchID(_ id: String) -> Bool {
        id.utf8.count == 32 && id.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }
}
