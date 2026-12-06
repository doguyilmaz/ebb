import EbbCore

protocol FolderDuplicatesClient: AnyObject, Sendable {
    func startFolderDuplicates(_ request: FolderDuplicatesRequest) async throws -> FolderDuplicatesState
    func folderDuplicates(id: String) async throws -> FolderDuplicatesState
    func cancelFolderDuplicates(id: String) async throws -> FolderDuplicatesState
}
